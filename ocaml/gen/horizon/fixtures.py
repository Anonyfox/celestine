"""Generate the horizon-event reference from DE440, without loading Celestine.

Run with Skyfield 1.54 and NumPy 2.4.4. The positional argument is the
locally downloaded, hash-checked DE440 kernel. Skyfield's bundled historical
Earth rotation data are used without a network or local IERS update.
"""
import argparse
import hashlib
from contextlib import closing
import json
from pathlib import Path

import numpy as np
from skyfield.api import load, load_file, wgs84

SHA256 = "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5"
ROOT = Path(__file__).resolve().parents[3]
OUTPUT = ROOT / "ocaml/test/horizon/de440-events.json"
SOURCE = "https://ssd.jpl.nasa.gov/ftp/eph/planets/bsp/de440.bsp"
# id, (lat, east lon, metres), UT1 date, local offset into date (hours),
# duration (hours), body, threshold. 'meridian' selects hour-angle roots.
CASES = [
    ("greenwich-solar-limb", (51.4779, -0.0015, 46), (2000, 3, 20), 0, 24, "Sun", "sunrise"),
    ("greenwich-solar-centre", (51.4779, -0.0015, 46), (2000, 3, 20), 0, 24, "Sun", 0),
    ("atacama-lunar-limb", (-23.029, -67.755, 5050), (2004, 6, 8), 0, 48, "Moon", "moonrise"),
    ("atacama-lunar-centre", (-23.029, -67.755, 5050), (2004, 6, 8), 0, 24, "Moon", 0),
    ("sydney-civil", (-33.8688, 151.2093, 58), (2012, 12, 21), -11, 24, "Sun", "civil"),
    ("sydney-nautical", (-33.8688, 151.2093, 58), (2012, 12, 21), -11, 24, "Sun", "nautical"),
    ("sydney-astronomical", (-33.8688, 151.2093, 58), (2012, 12, 21), -11, 24, "Sun", "astronomical"),
    ("tromso-midnight-sun", (69.6492, 18.9553, 10), (2000, 6, 20), 0, 48, "Sun", "sunrise"),
    ("tromso-polar-night", (69.6492, 18.9553, 10), (2000, 12, 20), 0, 48, "Sun", "sunrise"),
    ("arctic-grazing-pair", (66.55, 25.73, 0), (2000, 6, 21), 19, 6, "Sun", "grazing"),
    ("arctic-lunar-shoulder", (88.8989, 130.7108, 0), (2006, 1, 4), 10, 7, "Moon", -8.7263),
    ("equatorial-venus", (-0.1807, -78.4678, 2850), (2004, 6, 8), 0, 24, "Venus", 20),
    ("date-line-midnight", (12, 180, 0), (2000, 3, 20), 23 + 40 / 60, 50 / 60, "Sun", "meridian"),
    ("moon-upper-lower", (19.8206, -155.4681, 4205), (2010, 1, 11), 0, 54, "Moon", "meridian"),
    ("south-pole-centre", (-90, 37, 2835), (2000, 12, 20), 0, 48, "Sun", 0),
    ("north-pole-seasonal-rise", (90, 71, 0), (2000, 3, 18), 0, 120, "Sun", 0),
    ("north-pole-meridian", (90, 71, 0), (2000, 6, 20), 0, 24, "Sun", "meridian"),
]


def generate(eph, ts, case):
    name, (lat, lon, h), date, hours, duration, body_name, horizon = case
    observer = eph["earth"] + wgs84.latlon(lat, lon, elevation_m=h)
    body = eph["venus barycenter" if body_name == "Venus" else body_name]
    start = ts.ut1_jd(ts.ut1(*date).ut1 + hours / 24).tt
    end = ts.ut1_jd(ts.ut1(*date).ut1 + (hours + duration) / 24).tt
    # Skyfield's .apparent() includes light time, deflection and aberration.
    # .altaz() with no atmospheric parameters returns unrefracted altitude.
    def place(jd):
        return observer.at(ts.tt_jd(jd)).observe(body).apparent()

    def altitude(jd):
        alt, _, distance = place(jd).altaz()
        if horizon in ("sunrise", "moonrise"):
            radius = 695700 if horizon == "sunrise" else 1737.4
            return alt.degrees + 34 / 60 + np.rad2deg(np.arcsin(radius / distance.km))
        return alt.degrees

    grid = np.linspace(start, end, int(np.ceil(duration * 60)) + 1)
    if horizon == "grazing":
        # Specify a real threshold 0.002 degrees above DE440's daily minimum.
        # It gives two sun-centre crossings close together inside one search.
        values = altitude(grid)
        j = int(np.argmin(values))
        lo, hi = grid[j - 1], grid[j + 1]
        for _ in range(32):
            a, b = np.array([2 * lo + hi, lo + 2 * hi]) / 3
            f, g = altitude(np.array([a, b]))
            if f < g:
                hi = b
            else:
                lo = a
        horizon = round(float(altitude((lo + hi) / 2)) + 0.002, 9)
    if horizon == "meridian":
        def angle(jd):
            return place(jd).hadec()[0].radians

        def residual(jd):
            return np.sin(angle(jd))
    else:
        altitude_limit = {"civil": -6, "nautical": -12, "astronomical": -18,
                          "sunrise": 0, "moonrise": 0}.get(horizon, horizon)

        def residual(jd):
            return altitude(jd) - altitude_limit

    values = residual(grid)
    starts = np.nonzero(np.signbit(values[:-1]) != np.signbit(values[1:]))[0]
    events = []
    if len(starts):
        lo, hi = grid[starts], grid[starts + 1]
        negative = np.signbit(values[starts])
        for _ in range(30):
            mid = lo + (hi - lo) / 2
            same = np.signbit(residual(mid)) == negative
            lo, hi = np.where(same, mid, lo), np.where(same, hi, mid)
        roots = lo + (hi - lo) / 2
        if horizon == "meridian":
            kinds = np.where(np.cos(angle(roots)) > 0, "upper", "lower")
        else:
            kinds = np.where(negative, "rise", "set")
        events = [
            {"jd": float(t), "jdUT": float(ts.tt_jd(t).ut1), "kind": str(k)}
            for t, k in zip(roots, kinds)
        ]
    row = dict(id=name, observer=dict(latitude=lat, longitude=lon, elevation=h),
               body=body_name, startTT=float(start), endTT=float(end), events=events)
    reference = place(start)
    row["startAltitude"] = float(reference.altaz()[0].degrees)
    hour_angle = float(reference.hadec()[0].degrees)
    row["startHourAngle"] = (hour_angle + 180) % 360 - 180
    if horizon == "meridian":
        row["type"] = "meridian"
    else:
        row.update(type="altitude", horizon=horizon, initial="above" if values[0] > 0 else "below")
    return row


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("de440", type=Path)
    args = parser.parse_args()
    with args.de440.open("rb") as f:
        assert hashlib.file_digest(f, "sha256").hexdigest() == SHA256, "Unexpected DE440 kernel"
    ts = load.timescale(builtin=True)
    with closing(load_file(str(args.de440))) as ephemeris:
        fixture = {"kernel": "JPL DE440", "source": SOURCE, "sha256": SHA256,
                   "skyfield": "1.54", "cases": [generate(ephemeris, ts, c) for c in CASES]}
    OUTPUT.write_text(json.dumps(fixture, indent=2, allow_nan=False) + "\n")
