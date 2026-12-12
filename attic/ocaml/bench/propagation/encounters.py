"""Find Chiron's three closest Saturn passages on a monthly grid and fetch
independent apparent geocentric directions before, around and after each."""

import csv, json, sys
from pathlib import Path
from urllib.parse import urlencode

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "ocaml/gen/accuracy"))
from rewrite_audit import fetch


def rows(**args):
    q = {"COMMAND": "2060;", "CSV_FORMAT": "YES", "OBJ_DATA": "NO", **args}
    url = "https://ssd.jpl.nasa.gov/api/horizons.api?format=json&" + urlencode(
        {k: f"'{v}'" for k, v in q.items()}
    )
    raw = json.loads(fetch(url))["result"]
    return list(
        csv.reader(raw.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines())
    )


samples = []
for century in range(1600, 2500, 100):
    vectors = rows(
        CENTER="500@6",
        EPHEM_TYPE="VECTORS",
        START_TIME=f"{century}-01-03",
        STOP_TIME=f"{century + 100}-01-02",
        STEP_SIZE="30 d",
        VEC_TABLE="1",
        OUT_UNITS="AU-D",
        VEC_CORR="NONE",
    )
    samples.extend(
        (float(r[0]), sum(float(v) ** 2 for v in r[2:5]) ** 0.5) for r in vectors
    )
minima = sorted(
    (
        r
        for i, r in enumerate(samples[1:-1], 1)
        if r[1] < min(samples[i - 1][1], samples[i + 1][1])
    ),
    key=lambda r: r[1],
)[:3]
dates = sorted(
    t + d
    for t, _ in minima
    for d in [-180.125, -30.125, -1.125, 0.125, 1.125, 30.125, 180.125]
)
obs = rows(
    CENTER="500@399",
    EPHEM_TYPE="OBSERVER",
    TLIST="\n".join(map(str, dates)),
    TIME_TYPE="TT",
    CAL_FORMAT="JD",
    QUANTITIES="31",
    EXTRA_PREC="YES",
)
assert [float(r[0]) for r in obs] == dates
data = {
    "source": "JPL Horizons, geocentric observer quantity 31, TT",
    "saturnRangeMinimaOn30DayGrid": minima,
    "rows": [[float(r[0]), float(r[-3]), float(r[-2])] for r in obs],
}
(root / "ocaml/test/accuracy/chiron-encounters.json").write_text(
    json.dumps(data, indent=2) + "\n"
)
