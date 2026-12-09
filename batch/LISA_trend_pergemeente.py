"""Leidt de banentrend per gemeente in het claimbasisjaar af, per werksubsector, voor PrivData/TrendBasisjaar.

Per gemeente en per subsector een lineaire trend (kleinste kwadraten) op de LISA-jaargangen van het venster, doorgetrokken naar
het doeljaar; een gemeente zonder banen in een subsector in een jaar telt daar als nul. De gemeente is het gemeentenummer in de
jaarbestanden, dat in een levering voor alle jaren op de indeling van het leveringsjaar staat. De sector volgt uit de SBI-code met
dezelfde tabel en dezelfde exacte koppeling op tekst als WritePrivData/LISA/Punten in het model: SBI-code naar TIGRIS-sector
(TXL11_rel) en die naar de werksubsector van Classifications/Actor/TXLJobs11/Jobs6_rel. Die laatste koppeling staat hieronder als
SUBSECTOR en moet met Actor.dms meelopen.

Waarom buiten het model: de jaarbestanden van het venster staan niet in de brondata die het model leest, alleen het resultaat. Bij
een nieuwe LISA-jaargang, een ander venster of een andere indeling komt er een bestand met een hoger versienummer naast; het script
schrijft eerst <uit>.deel en overschrijft nooit een bestaand bestand.

Met --vorige neemt het script een werksubsector die gelijk is aan een of meer subsectoren van de vorige indeling over uit het bestand
van die indeling, en verdeelt het een subsector die gesplitst is naar de aandelen in de trend die het zelf berekent (UIT_VORIGE en
VERDEELD). Zo blijft een ongewijzigde subsector per gemeente gelijk aan het vorige bestand; de trend van dit script valt per gemeente
niet precies samen met v1, om een reden die niet bekend is (pbl-nl/model-RSopen#14).

Nodig: Python 3 met pandas.
Gebruik: python batch/LISA_trend_pergemeente.py <map met LISA<lev>_<jaar>_bas.csv> <SBI-tabel> <uit.csv> [--levering 2023] [--van 2012] [--tot 2022] [--doeljaar 2023] [--vorige <bestand>]
"""
import argparse
import os
import sys
from pathlib import Path

import numpy as np
import pandas as pd

# Volgorde van TXL11_rel in de SBI-tabel, gelijk aan Classifications/Actor/TXLJobs11/name.
TXL11 = ['industrie', 'Nijverheid', 'transport', 'Ov_consumentendiensten', 'dir_consumentendiensten',
         'Zak_dienstverlening', 'Detailhandel', 'Logistiek', 'zorg', 'overheid_onderwijs', 'Landbouw']
# Classifications/Actor/TXLJobs11/Jobs6_rel; Landbouw valt buiten werken.
SUBSECTOR = {'industrie': 'Industrie_energie', 'Nijverheid': 'Bouw_installatie', 'transport': 'Logistiek_vervoer',
             'Ov_consumentendiensten': 'Detailhandel_consumentendiensten', 'dir_consumentendiensten': 'Detailhandel_consumentendiensten',
             'Zak_dienstverlening': 'Zak_dienstverlening', 'Detailhandel': 'Detailhandel_consumentendiensten', 'Logistiek': 'Logistiek_vervoer',
             'zorg': 'Overheid_kw_diensten', 'overheid_onderwijs': 'Overheid_kw_diensten'}
# Classifications/Actor/Jobs6/name, de kolommen van het bestand.
KOLOMMEN = ['Industrie_energie', 'Bouw_installatie', 'Logistiek_vervoer', 'Detailhandel_consumentendiensten', 'Zak_dienstverlening', 'Overheid_kw_diensten']
# Met --vorige: de werksubsectoren die de som zijn van subsectoren van de vorige indeling, en de subsector van de vorige
# indeling die over meer werksubsectoren verdeeld is.
UIT_VORIGE = {'Logistiek_vervoer': ['Logistiek'], 'Detailhandel_consumentendiensten': ['Detailhandel', 'Ov_consumentendiensten'],
              'Zak_dienstverlening': ['Zak_dienstverlening'], 'Overheid_kw_diensten': ['Overheid_kw_diensten']}
VERDEELD = {'Nijverheid': ['Industrie_energie', 'Bouw_installatie']}


def sbi_naar_txl11(pad: Path) -> pd.Series:
    sbi = pd.read_csv(pad, sep=';', dtype={'SBI2008': str}).dropna(subset=['TXL11_rel'])
    return pd.Series([TXL11[int(r)] for r in sbi['TXL11_rel']], index=sbi['SBI2008'].str.lower())


def banen(lisa_dir: Path, levering: int, jaren: list, txl: pd.Series) -> pd.DataFrame:
    delen = []
    for jaar in jaren:
        df = pd.read_csv(lisa_dir / f'LISA{levering}_{jaar}_bas.csv', sep=';', usecols=['banen', 'gemnr', 'sbi08'], dtype={'sbi08': str})
        df['sub'] = df['sbi08'].str.lower().map(txl).map(SUBSECTOR)
        zonder = df['sbi08'].str.lower().map(txl).isna()
        print(f'{jaar}: {df["banen"].sum()} banen, waarvan {df.loc[zonder, "banen"].sum()} met een SBI-code die niet in de tabel staat')
        g = df.dropna(subset=['sub']).groupby(['gemnr', 'sub'])['banen'].sum().reset_index()
        g['jaar'] = jaar
        delen.append(g)
    return pd.concat(delen, ignore_index=True)


def trend(d: pd.DataFrame, jaren: list, doeljaar: int) -> pd.DataFrame:
    tabel = d.pivot_table(index=['gemnr', 'sub'], columns='jaar', values='banen', aggfunc='sum', fill_value=0)
    tabel = tabel.reindex(columns=jaren, fill_value=0)
    t = np.array(jaren, dtype=float)
    # De voorspelling van de kleinste-kwadratenlijn in het doeljaar is een gewogen som van de jaarwaarden.
    gewicht = 1 / len(t) + (t - t.mean()) * (doeljaar - t.mean()) / ((t - t.mean()) ** 2).sum()
    waarde = pd.Series(tabel.to_numpy(dtype=float) @ gewicht, index=tabel.index)
    uit = waarde.unstack('sub').reindex(columns=KOLOMMEN).fillna(0.0).round(1)
    uit.index.name = 'gemnr'
    return uit


def op_vorige(uit: pd.DataFrame, vorige: pd.DataFrame) -> pd.DataFrame:
    vorige = vorige.set_index('gemnr')
    if set(vorige.index) != set(uit.index):
        sys.exit(f'{len(set(vorige.index) ^ set(uit.index))} gemeenten staan maar in een van de twee bestanden')
    vorige = vorige.reindex(uit.index)
    nieuw = pd.DataFrame(index=uit.index, columns=KOLOMMEN, dtype=float)
    for k, oud in UIT_VORIGE.items():
        nieuw[k] = vorige[oud].sum(axis=1)
    for oud, delen in VERDEELD.items():
        # Het aandeel van elk deel in de eigen trend; een gemeente zonder positieve trend in de delen krijgt het landelijke aandeel.
        positief = uit[delen].clip(lower=0)
        totaal = positief.sum(axis=1)
        aandeel = positief.div(totaal.where(totaal > 0), axis=0)
        aandeel.loc[totaal <= 0, delen] = (positief.sum() / positief.sum().sum()).to_numpy()
        for d in delen:
            nieuw[d] = vorige[oud] * aandeel[d]
    return nieuw.round(1)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument('lisa_dir', type=Path)
    p.add_argument('sbi', type=Path)
    p.add_argument('uit', type=Path)
    p.add_argument('--levering', type=int, default=2023)
    p.add_argument('--van', type=int, default=2012)
    p.add_argument('--tot', type=int, default=2022)
    p.add_argument('--doeljaar', type=int, default=2023)
    p.add_argument('--vorige', type=Path, help='het bestand van de vorige indeling, waaruit de ongewijzigde subsectoren komen')
    a = p.parse_args()
    if a.uit.exists():
        sys.exit(f'{a.uit} bestaat al en wordt niet overschreven')

    jaren = list(range(a.van, a.tot + 1))
    uit = trend(banen(a.lisa_dir, a.levering, jaren, sbi_naar_txl11(a.sbi)), jaren, a.doeljaar)
    if a.vorige:
        vorige = pd.read_csv(a.vorige)
        uit = op_vorige(uit, vorige)
        print('\nsom per subsector van de vorige indeling:')
        for k in vorige.columns.drop('gemnr'):
            print(f'  {k:22s} {vorige[k].sum():12.1f}')
    print(f'\n{len(uit)} gemeenten; som per subsector:')
    for k in KOLOMMEN:
        print(f'  {k:22s} {uit[k].sum():12.1f}')
    print(f'  negatieve waarden: {int((uit < 0).sum().sum())}')

    deel = a.uit.with_name(a.uit.name + '.deel')
    a.uit.parent.mkdir(parents=True, exist_ok=True)
    uit.reset_index().to_csv(deel, index=False)
    os.replace(deel, a.uit)
    print(f'geschreven: {a.uit}')


if __name__ == '__main__':
    main()
