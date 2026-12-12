"""Attribute the time of minimum separation by substituting each measured ray.
All-Horizons roots use high precision equatorial vectors. For mixed pairs,
deduce the common rotation from the two frames Horizons printed at each TT.
"""

import json
from pathlib import Path
import subprocess
import sys
import numpy as np


def cart(x):
    l, b = np.deg2rad(x.T)
    return np.array([np.cos(l) * np.cos(b), np.sin(l) * np.cos(b), np.sin(b)]).T


def angle3(a, b):
    return np.rad2deg(
        np.arctan2(np.linalg.norm(np.cross(a, b), axis=1), (a * b).sum(1))
    )


def rt(a, b, n=25):
    x = np.arange(-12, 13) / 32
    v = angle3(a, b) ** 2
    u = abs(x) <= n / 64
    q = np.polynomial.Polynomial.fit(x[u], (v - v[12])[u], 7).deriv().roots()
    return min(v.real for v in q if abs(v.imag) < 1e-8 and abs(v.real) < 0.1) * 86400


data = json.loads(Path("ocaml/test/accuracy/giant-centres.json").read_text())["passes"]
epochs = [v[0] for v in data["599"]]
runner = """
import fs from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
const {getPosition} = await import(pathToFileURL(resolve(process.argv[1], 'ephemeris.js')));
const t=JSON.parse(fs.readFileSync(0,'utf8'));
console.log(JSON.stringify(t.map(jd=>['Jupiter','Saturn'].map(body=>{
  const p=getPosition(body,jd,{includeSpeed:false, includeNutation:true});
  return [p.longitude,p.latitude];
}))));
"""
result = subprocess.check_output(
    [
        "node",
        "--input-type=module",
        "-e",
        runner,
        sys.argv[1] if len(sys.argv) > 1 else "ocaml/js/dist",
    ],
    input=json.dumps(epochs).encode(),
)
mod = np.array(json.loads(result)).reshape(3, 25, 2, 2)
for i in range(3):
    ar = [np.array(data[str(k)]).reshape(3, 25, 5)[i] for k in (599, 699, 5, 6)]
    j, s, jb, sb = [cart(x[:, 1:3]) for x in ar]

    # Infer Horizons' rotation about the common equinox from the same observation's
    # two reported frames. Smooth the quantization in the printed ecliptic columns.
    def eps(x):
        eq, ec = cart(x[:, 1:3]), cart(x[:, 3:5])
        return (
            np.arctan2(eq[:, 2], eq[:, 1]) - np.arctan2(ec[:, 2], ec[:, 1]) + np.pi
        ) % (2 * np.pi) - np.pi

    x = np.arange(-12, 13) / 32
    ep = np.polynomial.Polynomial.fit(x, (eps(ar[0]) + eps(ar[1])) / 2, 4)(x)

    def equ(x):
        X, Y, Z = cart(x).T
        return np.array(
            [X, Y * np.cos(ep) - Z * np.sin(ep), Y * np.sin(ep) + Z * np.cos(ep)]
        ).T

    J, S = [equ(z) for z in mod[i].transpose(1, 0, 2)]
    c = rt(j, s)
    A, B, D = [rt(a, b) - c for a, b in [(J, s), (j, S), (J, S)]]
    print(
        "centre-bary, centre offset from DE440, J,S,total, root stability, pos offset arcsec:",
        *(
            round(v, 5)
            for v in (
                c - rt(jb, sb),
                c,
                (A + D - B) / 2,
                (B + D - A) / 2,
                D,
                c - rt(j, s, 13),
                angle3(J, j)[12] * 3600,
                angle3(S, s)[12] * 3600,
            )
        ),
    )
