"""ELP/MPP02 lunar-laser-ranging constants (Chapront & Francou, 2003).

All polynomials here use arcseconds and Julian centuries of TT since J2000.
The two secular-motion adjustments follow setup_parameters in the pinned
ElpMpp02.cpp used by series.py. No sampled ephemeris enters these laws.
"""
from math import pi

AM = 0.074801329
XA = 2 * 0.002571881 / 3
DW1 = -0.32311
DEARTH = 0.01442
DGAMMA = 0.00069
DE = 0.00005
DEP = 0.00226
W1_RATE = 1732559343.73604 + DW1
ZETA_RATE = W1_RATE + 5028.79695


def corrected_motion(rate, b1, b2, b3, b4, b5):
    y = AM * b1 + XA * b5
    return (rate + (rate / W1_RATE - y) * DW1 + y / AM * DEARTH
            + W1_RATE * (pi / 648000) * (b2 * DGAMMA + b3 * DE + b4 * DEP))


def dms_arcseconds(d, m, s):
    return 3600 * d + 60 * m + s


w1 = (dms_arcseconds(218, 18, 59.95571) - 0.10525, W1_RATE, -6.8084 - 0.03794,
      0.006604, -0.00003169, 0)
w2 = (dms_arcseconds(83, 21, 11.67475) + 0.16826,
      corrected_motion(14643420.3171 + 0.08017, 0.311079095, -0.004482398,
                       -0.001102485, 0.001056062, 0.000050928),
      -38.2631, -0.045047, 0.00021301, 0)
w3 = (dms_arcseconds(125, 2, 40.39816) - 0.10760,
      corrected_motion(-6967919.5383 - 0.04317, -0.103837907, 0.000668287,
                       -0.001298072, -0.000178028, -0.000037342),
      6.359, 0.007625, -0.00003586, 0)
earth = (dms_arcseconds(100, 27, 59.13885) - 0.04012, 129597742.293 + DEARTH,
         -0.0202, 0.000009, 0.00000015, 0)
perihelion = (dms_arcseconds(102, 56, 14.45766) - 0.04854, 1161.24342, 0.529265,
              -0.00011814, 0.000011379, 0)
# IAU 2006 general precession in longitude, p_A. The four Delaunay
# arguments are differences, so the equinox rotation cancels from them.
precession = (0, 5028.796195, 1.1054348, 0.00007964, -0.000023857, -0.0000000383)


def difference(a, b, offset=0):
    return [(x - y) + (offset if i == 0 else 0) for i, (x, y) in enumerate(zip(a, b))]


LAWS = {
    "longitude": [a + p for a, p in zip(w1, precession)],
    "elongation": difference(w1, earth, 180 * 3600),
    "solar_anomaly": difference(earth, perihelion, 360 * 3600),
    "lunar_anomaly": difference(w1, w2),
    "latitude_argument": difference(w1, w3),
}
