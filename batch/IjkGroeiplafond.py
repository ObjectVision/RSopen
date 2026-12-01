r"""IJkt het groeiplafond per kern (ModelParameters/Wonen/Groeiplafond/Klasse/GroeiP95) aan de nieuwbouw in de BAG (#929).

Gebruik (op een regel):
    python batch\IjkGroeiplafond.py --bag-store <map> --brt <gpkg> --periode 2016-2026 [--uitvoer <txt>]

Voorbeeld:
    python batch\IjkGroeiplafond.py --bag-store %SourceDataDir%\RSopen\Vastgoed\BAG_20261008_History
        --brt %SourceDataDir%\RSopen\Grondgebruik\BRT\top10nl_Compleet-20260601.gpkg --periode 2016-2026
%SourceDataDir% staat voor de map die GeoDMS onder die naam kent; vul hem zelf in. Het script leest de BRT alleen.

Wat het script meet. Alles staat op blokken van 100 m. Een kern is een woonkernvlak van de BRT (visualisatiecode 18400 in de
lagen plaats_vlak en plaats_multivlak), zoals Zichtjaar_T/Impl/GroeiplafondKern hem afleidt: een cel van 25 m hoort bij het vlak
waar zijn midden in ligt, en een blok bij het vlak met het hoogste volgnummer onder zijn cellen. De grootte van een kern is het
aantal woningen in zijn blokken op 1 januari van het beginjaar. De nieuwbouw is elke woning met een bouwjaar in de periode in de
jaarset van 1 januari van het eindjaar. Een nieuwe woning hoort bij de kern van het dichtstbijzijnde kernblok binnen
MAX_AFSTAND, en verder weg bij geen kern. De groei van een kern is zijn nieuwbouw gedeeld door zijn grootte, omgerekend naar tien
jaar. Per kernklasse geeft het script het 95e percentiel van die groei over de kernen van de klasse met woningen, als fractie,
in de vorm van het attribuut GroeiP95.
"""
import argparse
import sys
from pathlib import Path

import numpy as np
import pyogrio
from rasterio import features
from rasterio.transform import from_origin
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))
import IjkDichtheidsrem as ijk  # noqa: E402

B = 4                                            # cellen van 25 m per blok van 100 m, per richting
KLASSEN = [0, 500, 2_000, 5_000, 20_000, 50_000]  # ondergrenzen van Groeiplafond/Klasse, in woningen
KLASNAAM = ['onder500', 'van500tot2000', 'van2000tot5000', 'van5000tot20000', 'van20000tot50000', 'vanaf50000']
MAX_AFSTAND = 1000                               # m, zoals Groeiplafond/ZoekStraal
PERCENTIEL = 95
WOONKERN = 18400                                 # visualisatiecode van 'Plaats - woonkern' in Classifications/Grondgebruik/BRT
LAGEN = ['top10nl_plaats_vlak', 'top10nl_plaats_multivlak']


def blok(a):
    """Telt een kaart van 25 m op naar blokken van 100 m."""
    assert a.shape == (ijk.H, ijk.W), a.shape
    return a.reshape(ijk.H // B, B, ijk.W // B, B).sum(axis=(1, 3))


def lees_woonkernen(gpkg):
    """Per blok van 100 m het volgnummer van het woonkernvlak (vanaf 1), 0 buiten een woonkern, en het aantal vlakken."""
    vlakken = []
    for laag in LAGEN:
        df = pyogrio.read_dataframe(gpkg, layer=laag, columns=['visualisatiecode'])
        vlakken += list(df.geometry[df['visualisatiecode'].astype(int) == WOONKERN])
    cel = features.rasterize(((g, i + 1) for i, g in enumerate(vlakken)), out_shape=(ijk.H, ijk.W),
                             transform=from_origin(0, 625_000, 25, 25), fill=0, dtype='int32')
    return cel.reshape(ijk.H // B, B, ijk.W // B, B).max(axis=(1, 3)), len(vlakken)


def groei_per_kern(vlak, nv, start, nieuw, jaren):
    """Per kern de grootte, de klasse en de groei per tien jaar als fractie, voor de kernen met woningen."""
    grootte = np.bincount(vlak.ravel(), weights=start.ravel(), minlength=nv + 1)
    afstand, (iy, ix) = ndimage.distance_transform_edt(vlak == 0, return_indices=True)
    toe = np.where(afstand * 100 <= MAX_AFSTAND, vlak[iy, ix], 0)
    erbij = np.bincount(toe.ravel(), weights=nieuw.ravel(), minlength=nv + 1)
    klasse = np.digitize(grootte, KLASSEN) - 1
    groei = erbij / np.maximum(grootte, 1) * 10.0 / jaren
    met = grootte[1:] > 0
    return grootte[1:][met], klasse[1:][met], groei[1:][met], erbij[0], int((~met).sum())


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--bag-store', type=Path, required=True, help='store van BAG-Tools, met pand.mmd en vbo.mmd')
    ap.add_argument('--brt', type=Path, required=True, help='top10nl_Compleet-<datum>.gpkg, zoals SourceData/Grondgebruik/BRT hem leest')
    ap.add_argument('--periode', required=True, help='beginjaar-eindjaar, bijvoorbeeld 2016-2026: voorraad op 1 januari van het beginjaar, nieuwbouw met bouwjaar vanaf het beginjaar tot het eindjaar')
    ap.add_argument('--uitvoer', type=Path, help='tekstbestand voor de tabel; zonder dit argument alleen op het scherm')
    a = ap.parse_args(argv)
    van, tot = (int(j) for j in a.periode.split('-'))

    vlak, nv = lees_woonkernen(a.brt)
    x, y, _, _ = ijk.woon_vbos(a.bag_store, int(f'{van}0101'), van)
    start = blok(ijk.naar_grid(x, y)[0].astype(np.float32))
    x, y, _, bouwjaar = ijk.woon_vbos(a.bag_store, int(f'{tot}0101'), tot - 1)
    nieuw = blok(ijk.naar_grid(x[bouwjaar >= van], y[bouwjaar >= van])[0].astype(np.float32))
    del x, y, bouwjaar

    grootte, klasse, groei, los, zonder = groei_per_kern(vlak, nv, start, nieuw, tot - van)
    regels = [f'BAG-store {a.bag_store}; voorraad op 1 januari {van}, nieuwbouw met bouwjaar {van} tot en met {tot - 1}',
              f'BRT {a.brt}; {nv} woonkernvlakken, waarvan {zonder} zonder woningen in een eigen blok',
              f'woningen bij het begin {start.sum():.0f}, nieuwbouw {nieuw.sum():.0f}, waarvan bij geen kern {los:.0f}',
              '',
              f'{"klasse":>18} {"kernen":>7} {"woningen":>10} {"p50":>7} {"p90":>7} {"p95":>7} {"p99":>7}']
    p95 = []
    for k, naam in enumerate(KLASNAAM):
        g = groei[klasse == k]
        q = np.percentile(g, [50, 90, PERCENTIEL, 99]) if g.size else [np.nan] * 4
        p95.append(q[2])
        regels.append(f'{naam:>18} {g.size:>7} {grootte[klasse == k].sum():>10.0f} ' + ' '.join(f'{v:>7.3f}' for v in q))
    regels += ['', 'groei per tien jaar als fractie; de regel voor ModelParameters/Wonen/Groeiplafond/Klasse:',
               'attribute<Float32> GroeiP95   : [' + ', '.join(f'{v:.3f}' for v in p95) + '];']
    tekst = '\n'.join(regels)
    print(tekst)
    if a.uitvoer:
        a.uitvoer.write_text(tekst + '\n', encoding='utf-8')


if __name__ == '__main__':
    main(sys.argv[1:])
