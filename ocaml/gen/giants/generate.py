"""Reproduce the two geometric models from the repository root (numpy, jplephem)."""

import hashlib
from pathlib import Path
import subprocess
import sys

generator = Path(__file__).resolve().parent
cache = Path(".cache/mercury-sextiles")
cache.mkdir(parents=True, exist_ok=True)
Path(".cache/giant-passes").mkdir(parents=True, exist_ok=True)
base = "https://raw.githubusercontent.com/ctdk/vsop87/faa11898fc4c683e068fc056a9a68c71534e0d42/"
pins = {
    "VSOP87E.ear": "d0781ee55a8215787c5d3dfc020a4c9f2ca61c1dbd8f7d67d5a96e6f7b47b5cb",
    "VSOP87E.jup": "cad69c1c50a9e0e37192cd8de2cc03d91f29fd895b57650e226326d6bda0af65",
    "VSOP87E.sat": "e32bee854f545af10f97291a4fe185fdd0ce1bd2727b92b1455f0cd5e610b70e",
    "VSOP87E.sun": "ef9fe6239d8c2c9b451dfd8dfa5fbaf1427003cf0d58e995a3c36c4e590cfbbc",
    "de440.bsp": "a4ce9bf9b3282becc9f4b2ac3cebe03a2ae7599981aabd7265fd8482fff7c4b5",
}
for name, digest in pins.items():
    path = cache / name
    if not path.exists():
        url = (
            "https://ssd.jpl.nasa.gov/ftp/eph/planets/bsp/de440.bsp"
            if name == "de440.bsp"
            else base + name
        )
        subprocess.run(
            ["curl", "-fsSL", "--retry", "3", "-o", str(path), url], check=True
        )
    assert hashlib.sha256(path.read_bytes()).hexdigest() == digest, name


def run(name, *args):
    subprocess.run([sys.executable, generator / name, *map(str, args)], check=True)


run("reflex.py")
# Fail visibly if a later satellite kernel changes the geometric training or
# holdout observations. Those changes require a fresh accuracy measurement.
for source, digest in {
    "train-599": "320848c0d07df5c19a125547887d4c94a5fe8fe24fdee3d4aae2f0bc271bf547",
    "train-699": "5a71c55679348e28140f61a5c139a40ee69e3ada487f808903f07e74a634fbb1",
    "hold-599": "595418d8020b2e0c44841300bc446c1c6687ba34c9b373b3b932167e1f174ba8",
    "hold-699": "1e33202814b7daaa7440008cddd3df180e8170890e5e282855a8ae518e51c1b9",
}.items():
    assert hashlib.sha256(Path(".cache/giant-passes", source+".json").read_bytes()).hexdigest() == digest, source
run("fit.py", 599, 48, 18, 2e-7)
run("fit.py", 699, 32, 18, 2e-7)
run("emit.py")
run("sun.py", cache / "VSOP87E.sun")
