"""Rebuild proofs against the current sources and the selected Node runtimes.

Run from the root using
uv run --python 3.13 --with numpy --with scipy formal/verify_ephemeris.py [node ...]
The fitting stage uses the existing Horizons cache or downloads missing vectors.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path

from coefficients import HERE, ROOT


def main():
    if not __debug__:
        raise RuntimeError("The audit requires Python assertions")
    lake = shutil.which("lake") or Path.home() / ".elan/bin/lake"
    subprocess.run([lake, "build"], cwd=HERE, check=True)
    subprocess.run(
        [
            "dune",
            "build",
            "@melange",
            "ocaml/test/harmonic_accuracy/accuracy.exe",
            "ocaml/test/harmonic_accuracy/generated/ocaml/test/harmonic_accuracy/phase_grid.js",
        ],
        cwd=ROOT,
        check=True,
    )
    subprocess.run(
        [ROOT / "_build/default/ocaml/test/harmonic_accuracy/accuracy.exe"],
        cwd=ROOT,
        check=True,
    )
    for node in sys.argv[1:] or ["node"]:
        binary = shutil.which(node)
        if not binary:
            raise FileNotFoundError(node)
        env = dict(os.environ, NODE=str(Path(binary).absolute()))
        subprocess.run([binary, "--version"], check=True)
        for script in ["host_grid.py", "coefficients.py"]:
            subprocess.run(
                [sys.executable, HERE / script], cwd=ROOT, env=env, check=True
            )
    subprocess.run(
        [sys.executable, HERE / "fit_experiment.py", "--search", "--certificate"],
        cwd=ROOT,
        check=True,
    )
    subprocess.run([sys.executable, HERE / "fit_certificate.py"], cwd=ROOT, check=True)


if __name__ == "__main__":
    main()
