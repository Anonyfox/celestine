"""Compile the fixture's IANA release into native test inputs, never shipped with JS."""
import hashlib
import json
import pathlib
import shutil
import subprocess
import sys
import tarfile
import tempfile

root = pathlib.Path(__file__).resolve().parents[3]
archive = pathlib.Path(sys.argv[1])
assert hashlib.sha256(archive.read_bytes()).hexdigest() == "e4a178a4477f3d0ea77cc31828ff72aa38feff8d61aa13e7e99e142e9d902be4"
cases = json.loads((root / "src/events/__fixtures__/local-day/iana.json").read_text())
with tempfile.TemporaryDirectory() as temp:
    tmp = pathlib.Path(temp)
    with tarfile.open(archive) as src:
        src.extractall(tmp, filter="data")
    subprocess.run(["zic", "-d", "zones", *"africa antarctica asia australasia europe northamerica southamerica etcetera".split()], cwd=tmp, check=True)
    for name in sorted({r["zone"] for r in cases}):
        path = root / "ocaml/test/zoneinfo" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(tmp / "zones" / ("Etc/UTC" if name == "UTC" else name), path)
