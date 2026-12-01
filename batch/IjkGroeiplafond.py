r"""IJkt het groeiplafond per kern (ModelParameters/Wonen/Groeiplafond/Klasse/GroeiP95) aan de nieuwbouw in de BAG (#929).

Gebruik (op een regel):
    python batch\IjkGroeiplafond.py --bag-store <map> --woonkern <tif> --periode 2016-2026 [--uitvoer <txt>]

Voorbeeld:
    python batch\IjkGroeiplafond.py --bag-store %SourceDataDir%\RSopen\Vastgoed\BAG_20261008_History
        --woonkern %LocalDataProjDir%\BaseData\Grondgebruik\BRT\IsWoonkern_20260601_Nederland.tif --periode 2016-2026
%SourceDataDir% en %LocalDataProjDir% staan voor de mappen die GeoDMS onder die namen kent; vul ze zelf in. De naam van de
woonkernkaart kan een hash bevatten (#878).

Wat het script meet. Alles staat op blokken van 100 m. Een kern is een aaneengesloten groep blokken (acht buren) met minstens
een cel van 25 m in een BRT-woonkern, zoals Zichtjaar_T/Impl/GroeiplafondKern hem afleidt. De grootte van een kern is het
aantal woningen in zijn blokken op 1 januari van het beginjaar. De nieuwbouw is elke woning met een bouwjaar in de periode in
de jaarset van 1 januari van het eindjaar. Een nieuwe woning hoort bij de grootste kern in de aaneengesloten groep van
kernblokken en blokken met minstens DREMPEL nieuwe woningen, zodat een nieuwe wijk aan de rand bij zijn kern telt; daarbuiten
bij de dichtstbijzijnde kern binnen MAX_AFSTAND, en verder weg bij geen kern. De groei van een kern is zijn nieuwbouw gedeeld
door zijn grootte, omgerekend naar tien jaar. Per kernklasse geeft het script het 95e percentiel van die groei over de kernen
van de klasse, als fractie, in de vorm van het attribuut GroeiP95.
"""
import argparse
import sys
from pathlib import Path

import numpy as np
import rasterio
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))
import IjkDichtheidsrem as ijk  # noqa: E402

B = 4                                            # cellen van 25 m per blok van 100 m, per richting
KLASSEN = [0, 500, 2_000, 5_000, 20_000, 50_000]  # ondergrenzen van Groeiplafond/Klasse, in woningen
KLASNAAM = ['onder500', 'van500tot2000', 'van2000tot5000', 'van5000tot20000', 'van20000tot50000', 'vanaf50000']
DREMPEL = 5                                      # nieuwe woningen in een blok om als wijk bij een kern te horen
MAX_AFSTAND = 1000                               # m, zoals Groeiplafond/ZoekStraal
PERCENTIEL = 95


def blok(a):
    """Telt een kaart van 25 m op naar blokken van 100 m."""
    assert a.shape == (ijk.H, ijk.W), a.shape
    return a.reshape(ijk.H // B, B, ijk.W // B, B).sum(axis=(1, 3))


def lees_woonkern(pad):
    """De woonkernkaart van 25 m als kaart van blokken die een kerncel bevatten."""
    with rasterio.open(pad) as r:
        a = r.read(1)
        nd = r.nodata
    kern = np.isfinite(a) & (a > 0)
    if nd is not None:
        kern &= a != nd
    return blok(kern.astype(np.uint8)) > 0


def groei_per_kern(kern, start, nieuw, jaren):
    """Per kern de grootte, de klasse en de groei per tien jaar als fractie."""
    acht = np.ones((3, 3), bool)
    lab, nk = ndimage.label(kern, structure=acht)
    ids = np.arange(1, nk + 1)
    grootte = np.concatenate([[0.0], ndimage.sum(start, lab, index=ids)])
    groep, ng = ndimage.label(kern | (nieuw >= DREMPEL), structure=acht)
    sleutel = np.where(kern, np.floor(grootte[lab]) * 1e4 + lab, -1.0)
    beste = np.concatenate([[-1.0], ndimage.maximum(sleutel, groep, index=np.arange(1, ng + 1))])
    toe = np.where(beste[groep] >= 0, np.mod(beste[groep], 1e4), 0).astype(np.int64)
    toe[groep == 0] = 0
    afstand, (iy, ix) = ndimage.distance_transform_edt(~kern, return_indices=True)
    dichtbij = np.where(afstand * 100 <= MAX_AFSTAND, lab[iy, ix], 0)
    toe = np.where(toe > 0, toe, dichtbij)
    erbij = np.bincount(toe.ravel(), weights=nieuw.ravel(), minlength=nk + 1)
    klasse = np.digitize(grootte, KLASSEN) - 1
    groei = erbij / np.maximum(grootte, 1) * 10.0 / jaren
    return grootte[1:], klasse[1:], groei[1:], erbij[0]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--bag-store', type=Path, required=True, help='store van BAG-Tools, met pand.mmd en vbo.mmd')
    ap.add_argument('--woonkern', type=Path, required=True, help='IsWoonkern van BaseData/Grondgebruik/BRT, op 25 m')
    ap.add_argument('--periode', required=True, help='beginjaar-eindjaar, bijvoorbeeld 2016-2026: voorraad op 1 januari van het beginjaar, nieuwbouw met bouwjaar vanaf het beginjaar tot het eindjaar')
    ap.add_argument('--uitvoer', type=Path, help='tekstbestand voor de tabel; zonder dit argument alleen op het scherm')
    a = ap.parse_args(argv)
    van, tot = (int(j) for j in a.periode.split('-'))

    kern = lees_woonkern(a.woonkern)
    x, y, _, _ = ijk.woon_vbos(a.bag_store, int(f'{van}0101'), van)
    start = blok(ijk.naar_grid(x, y)[0].astype(np.float32))
    x, y, _, bouwjaar = ijk.woon_vbos(a.bag_store, int(f'{tot}0101'), tot - 1)
    nieuw = blok(ijk.naar_grid(x[bouwjaar >= van], y[bouwjaar >= van])[0].astype(np.float32))
    del x, y, bouwjaar

    grootte, klasse, groei, los = groei_per_kern(kern, start, nieuw, tot - van)
    regels = [f'BAG-store {a.bag_store}; voorraad op 1 januari {van}, nieuwbouw met bouwjaar {van} tot en met {tot - 1}',
              f'woonkernkaart {a.woonkern}; {grootte.size} kernen',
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
