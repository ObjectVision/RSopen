"""Zet het schattingsrapport van de werkenlogit om in de tabel met coefficienten die de geschiktheid van werken leest.

Het rapport is BaseData/Suitabilities/Werken/Herschatting/Schatting/Rapport (Templates/Statistiek/Mlogit_T), met per parameter het
alternatief, de variabele, de coefficient, de standaardfout en de gecorrigeerde coefficient. De tabel heeft de vorm van
logitcoeff_mlogit_devType_<datum>.csv, die BaseData/Suitabilities/Werken/ReadCoefficientsT leest: eq;parm;estimate;stderr;z;p;min95;max95.
estimate is de gecorrigeerde coefficient, waarin de constante de trekking uit het referentiealternatief terugneemt; z, p en het
95-procentsinterval horen bij die estimate en de standaardfout, volgens de normale verdeling.

Waarom buiten het model: GeoDMS kent geen normale verdelingsfunctie voor de p-waarde. Het model leest alleen estimate. Het script
schrijft eerst <uit>.deel en overschrijft nooit een bestaand bestand.

Nodig: Python 3, zonder extra pakketten.
Gebruik: python batch/Mlogit_naar_coefficienten.py <mlogit_werken.txt> <uit.csv>
"""
import math
import os
import sys
from pathlib import Path

KOP_RAPPORT = 'alternatief;variabele;coefficient;standaardfout;gecorrigeerd'
KOP_TABEL = 'eq;parm;estimate;stderr;z;p;min95;max95'
Z95 = 1.959963984540054  # het 97,5-procentpunt van de standaardnormale verdeling


def lees_rapport(pad: Path) -> list:
    regels = pad.read_text(encoding='utf-8').splitlines()
    if not regels or regels[0].strip() != KOP_RAPPORT:
        sys.exit(f'{pad} begint niet met de kop van Mlogit_T/Rapport: {KOP_RAPPORT}')
    rijen = []
    for regel in regels[1:]:
        delen = regel.strip().split(';')
        if len(delen) != 5:
            break  # na de parameters volgen N, referentie en de loglikelihood, met twee velden per regel
        alternatief, variabele, _, se, gecorrigeerd = delen
        rijen.append((alternatief, variabele, float(gecorrigeerd), float(se)))
    if not rijen:
        sys.exit(f'{pad} bevat geen parameters')
    return rijen


def tabelregel(alternatief: str, variabele: str, estimate: float, se: float) -> str:
    if not (math.isfinite(estimate) and math.isfinite(se) and se > 0):
        sys.exit(f'{alternatief} {variabele}: geen eindige schatting met een positieve standaardfout ({estimate}, {se})')
    z = estimate / se
    p = math.erfc(abs(z) / math.sqrt(2))
    return ';'.join([alternatief, variabele, repr(estimate), repr(se), repr(z), repr(p), repr(estimate - Z95 * se), repr(estimate + Z95 * se)])


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    rapport, uit = Path(sys.argv[1]), Path(sys.argv[2])
    if uit.exists():
        sys.exit(f'{uit} bestaat al; kies een nieuwe datum in de naam')
    rijen = lees_rapport(rapport)
    deel = uit.with_name(uit.name + '.deel')
    with open(deel, 'w', encoding='utf-8', newline='\n') as f:
        f.write(KOP_TABEL + '\n')
        for rij in rijen:
            f.write(tabelregel(*rij) + '\n')
    os.replace(deel, uit)
    alternatieven = sorted({r[0] for r in rijen})
    print(f'{len(rijen)} coefficienten voor {len(alternatieven)} alternatieven ({", ".join(alternatieven)}) naar {uit}')


if __name__ == '__main__':
    main()
