"""Generate compact lunar longitude, latitude and range series from ELP/MPP02.
Select terms by physical amplitude before encoding phases and frequencies.
"""

import math
import sys
from pathlib import Path
from urllib.request import urlopen

from arguments import AM, XA, DW1, DEARTH, DGAMMA, DE, DEP, W1_RATE, ZETA_RATE, LAWS

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from packed import encode

ROOT = Path(__file__).resolve().parents[3]
SOURCE = "https://raw.githubusercontent.com/ytliu0/ElpMpp02/e25e08f6082a3f3211b3d14e062d935558ad3ea6/"
RAD = math.pi / 180
LONGITUDE_CUTOFF = 0.02  # arcseconds
LATITUDE_CUTOFF = 0.005  # arcseconds
RANGE_CUTOFF = 0.008  # km
PHASE_UNITS = 65536 / (2 * math.pi)  # units per radian for phases and rates per century
RANGE_SCALE = 384747.961370173 / 384747.980674318  # ELP/MPP02 distance normalization


def table(name):
    rows = urlopen(SOURCE + name).read().decode().splitlines()
    assert len(rows) - 1 == int(rows[0])
    return [list(map(float, s.split())) for s in rows[1:]]


def main_terms(name):
    """ELP/MPP02 main problem, with the published lunar laser ranging adjustment."""
    sec = math.pi / 648000
    dnu, dnp = (0.55604 + DW1) / W1_RATE, (-0.06424 + DEARTH) / W1_RATE
    factors = (-AM * dnu + dnp, (-0.08066 + DGAMMA) * sec,
               (0.01789 + DE) * sec, (-0.12879 + DEP) * sec,
               -XA * dnu + XA / AM * dnp)
    distance = name == "dist"
    scale = 1 - 2 * dnu / 3 if distance else 1
    for d, f, l, m, a, *derivatives in table("elp_main." + name):
        adjusted = a * scale + sum(b * k for b, k in zip(derivatives, factors))
        yield (int(d), int(m), int(l), int(f)), adjusted * (RANGE_SCALE if distance else 1)


# ELP/MPP02 J2000 phases and rates (degrees per Julian century). D, F, l, l'
# follow the same lunar laser ranging solution as Lunar_arguments.
angles = [(LAWS[k][0] / 3600, LAWS[k][1] / 3600)
          for k in ("elongation", "latitude_argument", "lunar_anomaly", "solar_anomaly")]
for d, m, s, rate in [
    (-108, 15, 3.216919, 538101628.66888),
    (-179, 58, 44.758419, 210664136.45777),
    (100, 27, 59.13885, 129597742.293),
    (-5, 26, 3.642778, 68905077.65936),
    (34, 21, 5.379392, 10925660.57335),
    (50, 4, 38.902495, 4399609.33632),
    (-46, 3, 4.354234, 1542482.57845),
    (-56, 20, 56.808371, 786547.897),
]:
    angles.append((d + m / 60 + s / 3600, rate / 3600))
angles.append((LAWS["longitude"][0] / 3600, ZETA_RATE / 3600))


def generate():
    lib = ROOT / "ocaml/lib"
    longitude = [(*key, round(a / RAD * 1e6)) for key, a in main_terms("long")
                 if abs(a) / RAD * 3600 >= LONGITUDE_CUTOFF]
    latitude = [(*key, round(a / RAD * 1e6)) for key, a in main_terms("lat")
                if abs(a) / RAD * 3600 >= LATITUDE_CUTOFF]
    distance = []
    for key, amplitude in main_terms("dist"):
        if not any(key):
            mean_range = amplitude
        elif abs(amplitude) >= RANGE_CUTOFF:
            distance.append((*key, round(amplitude * 1000)))

    def perturbations(file, units, cutoff):
        terms = []
        for r in table(file):
            amplitude = r[-2] * units
            if abs(amplitude) < cutoff:
                continue
            phase = (r[-1] + RAD * sum(v * p for v, (p, w) in zip(r, angles))) % (
                2 * math.pi
            )
            rate = RAD * sum(v * w for v, (p, w) in zip(r, angles))
            terms.append((round(amplitude), round(phase * PHASE_UNITS), round(rate * PHASE_UNITS)))
        return terms

    planetary = perturbations("elp_pert.longT0", 1e6 / RAD, LONGITUDE_CUTOFF / 0.0036)
    latitude_pert = perturbations("elp_pert.latT0", 1e6 / RAD, LATITUDE_CUTOFF / 0.0036)
    range_pert = perturbations("elp_pert.distT0", RANGE_SCALE * 1000, RANGE_CUTOFF * 1000)

    # cos(iD+jM+kl+nF) is unchanged when all four signs reverse.
    # Combine the radius amplitude with any longitude row using this angle;
    # all coefficients remain integers until the two independent sums run.
    def cosine_key(arguments):
        first = next((v for v in arguments if v), 0)
        return tuple(-v for v in arguments) if first < 0 else tuple(arguments)

    by_angle = {cosine_key(row[:4]): row[-1] for row in distance}
    assert len(by_angle) == len(distance)
    merged = [(*row, by_angle.pop(cosine_key(row[:4]), 0)) for row in longitude]
    merged.extend((*row[:4], 0, row[4]) for row in distance if cosine_key(row[:4]) in by_angle)
    assert len({cosine_key(row[:4]) for row in merged}) == len(merged)
    # Where longitude and range use the same frequency, retain both original
    # phases as integers. At load time rotate the range amplitude into the
    # sine/cosine basis of the longitude phase.
    by_frequency = {row[2]: row for row in range_pert}
    assert len(by_frequency) == len(range_pert)
    harmonics = []
    for amplitude, phase, frequency in planetary:
        other, offset, _ = by_frequency.pop(frequency, (0, phase, frequency))
        harmonics.append((amplitude, phase, frequency, other, offset - phase))
    range_only = [row for row in range_pert if row[2] in by_frequency]
    data = pack_tables(harmonics, latitude, latitude_pert, range_only, merged)
    # Round off floating arithmetic in sums of decimal source constants.
    # The secular rates retain 10 microarcseconds per Julian century.
    laws = []
    for name, coefficients in LAWS.items():
        numbers = [str(float(round(value, 5 if i < 2 else 12)))
                   for i, value in enumerate(coefficients)]
        laws.append(f"let {name}_law = ({', '.join(numbers)})")
    (lib / "moon_series.ml").write_text(
        f"(* Generated by gen/moon/series.py. *)\nlet mean_range_km = {mean_range:.9f}\n"
        + "\n".join(laws) + "\nlet data = {packed|" + data + "|packed}\n"
    )


def pack_tables(harmonics, latitude, latitude_pert, range_pert, longitude_range):
    values = []
    previous_frequency = 0
    previous_key = 0

    def frequencies(rows, paired=False):
        nonlocal previous_frequency
        values.append(len(rows))
        for amplitude, phase, frequency, *other in sorted(rows, key=lambda row: row[2]):
            # A radix-38 terminal represents -26..25. Positive amplitudes
            # 0..51 therefore fit a single printable byte with this bias.
            phase = (phase + 32768) % 65536 - 32768
            values.extend((amplitude - 26, phase, frequency - previous_frequency))
            previous_frequency = frequency
            if paired:
                radius, delta = other
                # With a full turn of 65536 integer units, a half turn is
                # exactly a sign change. Store the signed radius and its
                # small phase residual relative to positive quadrature.
                delta = (delta + 32768) % 65536 - 32768
                if delta < 0:
                    radius, delta = -radius, delta + 32768
                values.append(radius)
                if radius:
                    values.append(delta - 16384)

    def delaunay(rows):
        nonlocal previous_key
        values.append(len(rows))
        # Lexicographic angle order makes successive 13-bit keys monotone.
        for d, m, l, f, *coefficients in sorted(rows):
            assert 0 <= d <= 6 and -4 <= m <= 3 and -5 <= l <= 5 and -4 <= f <= 5
            key = ((d * 8 + m + 4) * 11 + l + 5) * 10 + f + 4
            values.append(key - previous_key)
            values.extend(coefficients)
            previous_key = key

    frequencies(harmonics, paired=True)
    delaunay(latitude)
    frequencies(latitude_pert)
    frequencies(range_pert)
    delaunay(longitude_range)
    data = encode(values, 38)
    assert "|packed}" not in data
    return data


if __name__ == "__main__":
    generate()
