"""Measure steady-state allocation using an unchanged native ephemeris worker.

Run with one or more binaries produced from ephemeris_bench.ml. OCaml prints
cumulative allocation at process exit. Subtracting runs with the same warmup
removes worker setup and first-use table decoding. Both measured counts are
whole passes over the 512-date corpus.
"""
import argparse
import os
from pathlib import Path
import re
import struct
import subprocess


def allocated_words(executable, body, speed, calls):
    reply = subprocess.run(
        [str(Path(executable).resolve())],
        input=f"{body} {speed} 512\n{body} {speed} {calls}\n",
        env={**os.environ, "OCAMLRUNPARAM": "v=0x400"},
        text=True,
        capture_output=True,
        check=True,
    )
    return int(re.search(r"^allocated_words: (\d+)$", reply.stderr, re.MULTILINE)[1])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workers", nargs="+", help="native ephemeris worker paths")
    parser.add_argument("--bodies", default="Moon,Ten,Catalog", help="comma-separated worker workloads")
    args = parser.parse_args()
    for binary in args.workers:
        for body in args.bodies.split(","):
            for speed in ["false", "true"]:
                large = allocated_words(binary, body, speed, 4096)
                small = allocated_words(binary, body, speed, 512)
                print(binary, body, speed, round((large - small) * struct.calcsize("P") / 3584), "bytes/call")
