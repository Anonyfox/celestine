"""Fit each Cartesian DE440 orbit and the independent geometric satellite reflex.
Chebyshev patches represent the smooth orbit; resolved Fourier modes span the
faster motion. No apparent-place or conjunction observations enter the fit.
"""

import sys, re, json
from pathlib import Path
import numpy as np
from numpy.polynomial import chebyshev as ch
from jplephem.spk import SPK

C = Path(".cache/giant-passes")
D = Path(".cache/mercury-sextiles")
AU = 149597870.7
ID = int(sys.argv[1])
sat = ID == 699


def data(kind):
    p = C / (kind + f"-{ID}.json")
    return np.array(json.loads(p.read_text()))


def fitreflex():
    train, hold = data("train"), data("hold")
    x = (train[:, 0] - 2451545) / 365250
    y = train[:, 1:]
    X = (hold[:, 0] - 2451545) / 365250
    Y = hold[:, 1:]
    periods = (
        [15.945421, 79.3215, 4.518212, 2.736915, 1.887802, 1.370218, 21.277, 550.48]
        if sat
        else [16.689018, 7.154553, 3.551181, 1.769137786]
    )
    periods += [p / 2 for p in periods[:4]]
    freqs = []
    res = y - y.mean(0)
    for period in periods:
        w = 2 * np.pi * 365250 / period

        def score(w):
            proj = np.exp(1j * w * x) @ res
            return np.real(proj.conj() @ proj)

        step = 2.0
        for _ in range(6):
            trial = w + np.arange(-6, 7) * step
            w = trial[np.argmax([score(z) for z in trial])]
            step /= 5
        freqs.append(w)

        def design(t):
            ph = t[:, None] * freqs
            return np.column_stack([np.ones(len(t)), np.cos(ph), np.sin(ph)])

        co = np.linalg.lstsq(design(x), y, rcond=None)[0]
        res = y - design(x) @ co
    print(
        "reflex km rms/max",
        np.mean(np.sum((Y - design(X) @ co) ** 2, axis=1)) ** 0.5 * AU,
        np.linalg.norm(Y - design(X) @ co, axis=1).max() * AU,
    )
    return freqs, co


def read(axisname):
    t = []
    for line in (D / ("VSOP87E." + axisname)).read_text().splitlines():
        if line.startswith(" VSOP"):
            axis, k = map(int, re.search(r"VARIABLE (\d).*\*T\*\*(\d)", line).groups())
        else:
            a, p, w = map(float, line.split()[-3:])
            t.append((axis - 1, k, a, p, w))
    return t


def geometry(t):
    jd = t * 365250
    with SPK.open(str(D / "de440.bsp")) as sp:
        x, y, z = (
            sp[0, ID // 100].compute(2451545.0, jd)
            - sp[0, 3].compute(2451545.0, jd)
            - sp[3, 399].compute(2451545.0, jd)
        ) / AU
    e = np.deg2rad(84381.448 / 3600)
    v = np.column_stack(
        [x, np.cos(e) * y + np.sin(e) * z, np.cos(e) * z - np.sin(e) * y]
    )
    for axis, k, a, p, w in read("ear"):
        if a * 0.201**k >= 1e-8:
            v[:, axis] += t**k * a * np.cos(w * t + p)
    return v


def waves(t, ws):
    return np.stack([np.cos(t[:, None] * ws), np.sin(t[:, None] * ws)], axis=2).reshape(
        len(t), -1
    )


def fit():
    nseg = int(sys.argv[2])
    deg = int(sys.argv[3])
    cut = float(sys.argv[4])
    m = 128
    z = np.cos(np.pi * (np.arange(m) + 0.5) / m)
    span = 0.201

    def dates(z):
        return ((np.arange(nseg)[:, None] * 2 + 1 + z) * span / nseg - span).ravel()

    t = dates(z)
    vt = dates(np.linspace(-1, 1, 79))
    # Pick only harmonics resolvable above the polynomial background.
    wmin = deg * nseg / span * 0.49
    rows = read("sat" if sat else "jup")
    ws = np.array(
        sorted({w for axis, k, a, p, w in rows if w > wmin and a * 0.201**k > cut})
    )
    # Merge near-coincident waves resolved poorly by a 400-year interval.
    selected = []
    for w in ws:
        if not selected or w - selected[-1] > 4:
            selected.append(w)
    ws = np.array(sorted(set(selected + [6283.0758499914, 2 * 6283.0758499914])))

    def refs(t, lab):
        p = C / f"geom-{ID}-{nseg}-{len(t)}-{lab}.npy"
        if not p.exists():
            np.save(p, geometry(t))
        return np.load(p)

    y = refs(t, "train")
    test = refs(vt, "hold")
    H = ch.chebvander(z, deg)
    Q = np.linalg.qr(H)[0]

    def reject(v):
        a = v.reshape(nseg, m, -1)
        return (a - Q @ (Q.T @ a)).reshape(len(t), -1)

    W = waves(t, ws)
    coeff = np.linalg.lstsq(reject(W), reject(y), rcond=1e-6)[0]
    yy = (y - W @ coeff).reshape(nseg, m, 3)
    patches = np.linalg.pinv(H) @ yy
    before = (ch.chebvander(np.linspace(-1, 1, 79), deg) @ patches).reshape(
        -1, 3
    ) + waves(vt, ws) @ coeff
    print(
        "before rms,p99, max",
        np.mean(np.sum((before - test) ** 2, axis=1)) ** 0.5 * AU,
        np.percentile(np.linalg.norm(before - test, axis=1) * AU, 99),
        np.max(abs(coeff)),
    )
    # Enforce endpoint value and slope by the minimum-norm coefficient update.
    for axis in range(3):
        v = patches[:, :, axis]
        der = ch.chebder(v.T).T
        lr = [ch.chebval(a, v.T) for a in [-1, 1]] + [
            ch.chebval(a, der.T) for a in [-1, 1]
        ]
        off = np.zeros((4, nseg))
        off[0, 1:] = (lr[1][:-1] - lr[0][1:]) * 0.5
        off[1, :-1] = -off[0, 1:]
        off[2, 1:] = (lr[3][:-1] - lr[2][1:]) * 0.5
        off[3, :-1] = -off[2, 1:]
        j = np.arange(deg + 1)
        constraints = np.array(
            [(-1.0) ** j, np.ones_like(j), -((-1.0) ** j) * j * j, j * j]
        )
        v += (np.linalg.pinv(constraints) @ off).T
    pred = (ch.chebvander(np.linspace(-1, 1, 79), deg) @ patches).reshape(
        -1, 3
    ) + waves(vt, ws) @ coeff
    err = np.linalg.norm(pred - test, axis=1) * AU
    print(
        ID,
        nseg,
        deg,
        "waves",
        len(ws),
        "km rms/p99/max",
        np.mean(err**2) ** 0.5,
        np.percentile(err, 99),
        err.max(),
    )
    f, c = fitreflex()
    patches[:, 0, :] += c[0]
    coeff = np.concatenate(
        [coeff, np.stack([c[1 : len(f) + 1], c[len(f) + 1 :]], axis=1).reshape(-1, 3)]
    )
    ws = np.r_[ws, f]
    np.savez(C / f"model-{ID}.npz", p=patches, w=ws, c=coeff)


fit()
