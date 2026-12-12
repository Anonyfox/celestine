"""Fetch heliocentric J2000 geometric states for the two exterior intervals."""

from pathlib import Path
import csv, hashlib, io, json, subprocess
from urllib.parse import urlencode
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
CACHE = ROOT / ".cache/small-orbits/vectors"
BODIES = {"chiron": "2060;", "ceres": "1;", "pallas": "2;", "juno": "3;", "vesta": "4;"}
# JD .5: start a day after Horizons' earliest guaranteed civil date and
# finish before its latest. Every fetch uses exactly the same four-day grid.
LO, HI = 2305449.5, 2634164.5


def states(body, a, b):
    CACHE.mkdir(parents=True, exist_ok=True)
    dates = np.arange(a, b + 0.1, 4.0)
    chunks = []
    for group in np.array_split(dates, (len(dates) + 2499) // 2500):
        q = dict(
            COMMAND=BODIES[body],
            CENTER="500@10",
            EPHEM_TYPE="VECTORS",
            START_TIME="JD" + str(group[0]),
            STOP_TIME="JD" + str(group[-1]),
            STEP_SIZE="4 d",
            TIME_TYPE="TDB",
            VEC_CORR="NONE",
            REF_PLANE="ECLIPTIC",
            REF_SYSTEM="ICRF",
            VEC_TABLE="2",
            OUT_UNITS="AU-D",
            CSV_FORMAT="YES",
            OBJ_DATA="NO",
        )
        url = "https://ssd.jpl.nasa.gov/api/horizons.api?format=json&" + urlencode(
            {k: f"'{v}'" for k, v in q.items()}
        )
        file = CACHE / (hashlib.sha256(url.encode()).hexdigest() + ".npy")
        if not file.exists():
            raw = json.loads(
                subprocess.check_output(
                    ["curl", "-fsSL", "--retry", "3", "--max-time", "150", url]
                )
            )["result"]
            if "$$SOE" not in raw:
                raise ValueError(raw[-1200:])
            rows = np.array(
                [
                    [float(r[j]) for j in (0, 2, 3, 4, 5, 6, 7)]
                    for r in csv.reader(
                        io.StringIO(raw.split("$$SOE")[1].split("$$EOE")[0].strip())
                    )
                ]
            )
            np.testing.assert_array_equal(rows[:, 0], group)
            np.save(file, rows)
        chunks.append(np.load(file, allow_pickle=False))
    return np.concatenate(chunks)


if __name__ == "__main__":
    for body in BODIES:
        for a, b in [(LO, 2378500.5), (2524588.5, HI)]:
            states(body, a, b)
        print(body, flush=True)
