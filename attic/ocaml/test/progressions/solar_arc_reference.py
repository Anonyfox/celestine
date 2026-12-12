"""Generate the three southern DSC references using Swiss Moshier, ERFA and DE440.
uv run --with pyswisseph==2.10.3.2 --with pyerfa --with skyfield==1.54 python solar_arc_reference.py de440.bsp
"""

import hashlib
import json
from pathlib import Path
import math
import sys
import erfa
import swisseph as swe
from skyfield.api import load, load_file
from skyfield.framelib import ecliptic_frame

root = Path(__file__).parent
case = next(
    q
    for q in json.loads((root / "angle_swiss.json").read_text())
    if q["angleMethod"] == "solar-arc" and q["axis"] == "descendant" and not q["aspect"]
)
birth, lat, lon = (case[k] for k in ("birth", "latitude", "longitude"))
kernel = Path(sys.argv[1])
with kernel.open("rb") as f:
    assert (
        hashlib.file_digest(f, "sha256").hexdigest()
        == "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5"
    )
e = load_file(str(kernel))
ts = load.timescale()


def geometric_dsc(angles):
    asc, _, armc = angles[:3]
    flipped = math.sin(math.radians(asc)) * math.cos(math.radians(armc)) < 0
    return (asc + (0 if flipped else 180)) % 360


def solar(u):
    tt = u + swe.deltat(u)
    t = ts.tt_jd(tt)
    jpl = e["earth"].at(t).observe(e["sun"]).apparent()
    return dict(
        ut=u,
        swiss=swe.calc_ut(u, swe.SUN, swe.FLG_MOSEPH | swe.FLG_NONUT)[0][0],
        de440=(
            jpl.frame_latlon(ecliptic_frame)[1].degrees
            - math.degrees(t._nutation_angles_radians[0])
        )
        % 360,
    )


angles = swe.houses_ex(birth, lat, lon, b"O", swe.FLG_NONUT)[1]
eps = math.degrees(erfa.obl80(birth, swe.deltat(birth)))
armc = math.degrees(erfa.gmst82(birth, 0)) + lon
out = dict(
    latitude=lat,
    longitude=lon,
    swissDSC=geometric_dsc(angles),
    swissDSCAtModelObliquity=geometric_dsc(
        swe.houses_armc(angles[2], lat, eps, b"O")[1]
    ),
    swissDSCAtModelFrame=geometric_dsc(swe.houses_armc(armc, lat, eps, b"O")[1]),
    birth=solar(birth),
    crossings=[
        dict(sign=int(h[3] / 30), target=h[0], **solar(birth + (h[0] - birth) / 365.25))
        for h in case["hits"]
    ],
)
(root / "solar_arc_swiss.json").write_text(json.dumps(out, indent=2) + "\n")
