"""Audit the real-arithmetic envelope against the shipped model tables, offline."""
from fractions import Fraction as Q
from pathlib import Path
import re

lib = Path(__file__).resolve().parents[1] / 'ocaml/lib'
T = Q('2.01')
tau = T / 10
# Rational lower/upper bounds for pi.
deg = 180 / Q('3.14159265358979')
rad = Q('3.14159265358980') / 180


def orders(file, name):
    text = (lib / file).read_text().split(f'let {name} = [|\n', 1)[1].split('\n|]', 1)[0]
    groups = []
    for row in re.findall(r'\[\|(.*?)\|\]', text, re.S):
        numbers = [Q(x.strip()) for x in row.split(';') if x.strip()]
        groups.append(list(zip(numbers[::3], numbers[1::3], numbers[2::3], strict=True)))
    assert groups and all(groups)
    return groups


def envelope(series, skip):
    value = rate = Q(0)
    for i, order in enumerate(series):
        for j, (a, phase, freq) in enumerate(order):
            if (i, j) in skip:
                assert phase == freq == 0
                continue
            term = abs(a)*tau**i/10**8
            value += term
            rate += term*(abs(freq)+i/tau)/365250
    return value, rate


radius = orders('earth_series.ml', 'radius')
rspan, rrate = envelope(radius, {(0, 0)})
rmin = radius[0][0][0]/10**8-rspan
assert rmin > Q('.98')
longitude = orders('solar_series.ml', 'longitude')
span, slope = envelope(longitude, {(0, 0), (1, 0)})
span = span*deg + (Q('.09033')+Q('20.4898')/rmin)/3600
slope = slope*deg + Q('20.4898')*rrate/(3600*rmin**2)
solar = (lib/'solar_series.ml').read_text()
constant = lambda name: Q(re.search(rf'^let {name} = (\S+)$', solar, re.M)[1])
for to_deg in [deg, 1/rad]:
    # Account for serialization of the affine centre as two binary64 literals.
    offset = abs(180 + longitude[0][0][0]*to_deg/10**8 - constant('origin'))
    drift = abs(longitude[1][0][0]*to_deg/(365250*10**8) - constant('motion'))
    assert span + offset + drift*tau*365250 < constant('excursion')
for to_deg in [deg, 1/rad]:
    mean_rate = longitude[1][0][0]*to_deg/(365250*10**8)
    assert Q('.94') < mean_rate-slope < mean_rate+slope < Q('1.03')
print(f'Solar excursion {float(span):.8f} deg, speed deviation {float(slope):.8f} deg/day')

screen = (lib/'longitude_enclosure.ml').read_text()
assert 'Solar_series.excursion +. extra' in screen
assert 'curvature = 2e-11;' in screen and 'block = 128.;' in screen
points = (lib/'lunar_points.ml').read_text()
args = (lib/'lunar_arguments.ml').read_text()
for name, cap in [('node',3), ('apogee',4)]:
    series = points.split(f'let true_{name} t =')[1].split('\nlet ')[0]
    terms = re.findall(r'([-\d.]+) \*\. wave',series)
    assert len(terms) == series.count('wave') and terms
    excursion = sum(abs(Q(x)) for x in terms)
    assert excursion < cap
    assert f'mean_{name} 0. {cap}.' in screen
    coeffs = re.search(rf'let mean_{name} t =\s+value \((.*?)\) t', args)[1]
    def coefficient(s):
        p, *q = s.split(' /. ')
        return Q(p.strip()) / (Q(q[0].strip()) if q else 1)
    _, _, c, d, e, f = map(coefficient,coeffs.split(','))
    curvature = (2*abs(c)+6*abs(d)*T+12*abs(e)*T**2+20*abs(f)*T**3)/36525**2
    assert curvature < Q('2e-11')
    print(f'Lunar {name}: radius {float(excursion):.4f} deg, curvature {float(curvature):.4g} deg/day²')

nut = (lib/'nutation.ml').read_text().split('let longitude_rate')[0]
amp = re.findall(r'\((\d+\.) \*\. sin',nut)
assert len(amp)+1 == nut.count('sin ') and '(-17206. -. (17.5 *. t))' in nut
nut_span = (sum(map(Q,amp))+17206+Q('17.5')*T)/3600000
# Every sine argument in nutation.ml is an integer linear combination of
# at most seven fundamental arguments (counting multiplicity). Each of the
# five fundamentals moves <14 deg/day. This deliberately overcounts rates.
nut_rate = nut_span*7*14*rad + Q('17.5')/(36525*3600000)
assert nut_span < Q('.006') and nut_rate < Q('.02')
print(f'Nutation radius {float(nut_span):.8f} deg, rate < {float(nut_rate):.8f} deg/day')
