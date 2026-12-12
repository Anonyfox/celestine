"""Generate new, mean-frame cusp references; no Celestine implementation is imported.
uv run --python 3.11 --with pyswisseph==2.10.3.2 python ocaml/test/houses/references.py
"""
import json
from pathlib import Path
import swisseph as swe

EPS = 23.439291111111
systems = dict(equal=b'A', whole_sign=b'W', porphyry=b'O', placidus=b'P',
               koch=b'K', regiomontanus=b'R', campanus=b'C')
rows = []
for armc, lat in [(0, 0), (89.99, -34), (132, 51.5), (278, -62),
                  (245, 90-EPS-0.01), (275, 90-EPS+0.01), (250, 78), (70, -78),
                  (39, 80), (274, -80)]:
    for name, code in systems.items():
        try:
            cusps, angles = swe.houses_armc(armc, lat, EPS, code)
        except swe.Error:
            if code not in (b'P', b'K'): raise
            cusps, angles = swe.houses_armc(armc, lat, EPS, b'O')
        rows.append([armc,lat,name.replace('_','-'),[round(x,10) for x in cusps],list(angles[:2])])
Path(__file__).with_name('cusps.json').write_text(json.dumps(dict(version=swe.version,obliquity=EPS,rows=rows),separators=(',',':'))+'\n')
