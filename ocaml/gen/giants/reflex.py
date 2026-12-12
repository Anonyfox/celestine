"""Sample geometric planet-centre displacement from its own system barycentre.
Independent cadences and epochs separate training and validation.
"""

import json, subprocess, urllib.parse
from pathlib import Path

C = Path(".cache/giant-passes")
for label, lo, hi, n in [
    ("train", 2378200.173, 2524860.463, 8192),
    ("hold", 2378512.879, 2524560.795, 4096),
]:
    for id in (599, 699):
        p = C / f"{label}-{id}.json"
        if p.exists():
            continue
        q = dict(
            COMMAND=id,
            CENTER=f"500@{id // 100}",
            EPHEM_TYPE="VECTORS",
            START_TIME="JD" + str(lo),
            STOP_TIME="JD" + str(hi),
            STEP_SIZE=n,
            TIME_TYPE="TDB",
            REF_PLANE="ECLIPTIC",
            REF_SYSTEM="ICRF",
            VEC_CORR="NONE",
            VEC_TABLE="1",
            OUT_UNITS="AU-D",
            CSV_FORMAT="YES",
            OBJ_DATA="NO",
        )
        u = (
            "https://ssd.jpl.nasa.gov/api/horizons.api?format=json&"
            + urllib.parse.urlencode({k: "'" + str(v) + "'" for k, v in q.items()})
        )
        raw = json.loads(subprocess.check_output(["curl", "-fsSL", "--retry", "3", u]))
        r = raw.get("result", "")
        assert "$$SOE" in r, str(raw)[:900]
        rows = [
            [float(s.split(",")[i]) for i in [0, 2, 3, 4]]
            for s in r.split("$$SOE")[1].split("$$EOE")[0].strip().splitlines()
        ]
        assert len(rows) == n + 1 and abs(rows[0][0] - lo) < 1e-8
        print(id, label, len(rows), flush=True)
        p.write_text(json.dumps(rows))
