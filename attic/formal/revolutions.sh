#!/bin/sh
# Rebuild the isolated J2000 proofs from the existing initial states.
set -eu
cd "$(dirname "$0")"
lake build
lake env lean AuditPrinciples.lean
python3 seed_domains.py
out=.lake/build/lib/lean
lake env lean -DwarningAsError=true --root=.lake -o "$out/Epoch.olean" .lake/Epoch.lean
lake env lean -DwarningAsError=true DriftExample.lean
for module in RevolutionData RevolutionTest RevolutionShort RevolutionDayData RevolutionDay RevolutionNetData RevolutionNet; do
  lake env lean -DwarningAsError=true -o "$out/$module.olean" "$module.lean"
done
lake env lean -DwarningAsError=true RevolutionWindow.lean
lake env lean -DwarningAsError=true RevolutionExample.lean
