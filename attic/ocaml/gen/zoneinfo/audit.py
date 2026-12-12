"""Cross-check shipped test zones against Python's independent zoneinfo reader."""
import datetime as dt
import json
from pathlib import Path
import subprocess
import sys
import struct
import zoneinfo

root = Path(__file__).resolve().parents[3]
zones = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else root / "ocaml/test/zoneinfo"
js = """
import {readFileSync} from 'node:fs';
import {zoneFromTZif} from './ocaml/js/dist/time.js';
import {createInterface} from 'node:readline';
const lines=createInterface({input:process.stdin});
let count=0;
for await (const line of lines){
  const [path,rows]=JSON.parse(line);
  const at=zoneFromTZif(readFileSync(path));
  for (const [t,expected] of rows){
    let got;try {got=at(t)}catch(e){if(expected!==null) throw Error(path+' '+t+' unexpectedly rejected',{cause:e});got=null}
    if(got!==expected) throw Error(path+' '+t+' '+got+' vs '+expected);
    count++;
  }
}
console.log(count+' exact UTC offset checks against Python zoneinfo');
"""
proc=subprocess.Popen(["node","--input-type=module","-e",js],cwd=root,stdin=subprocess.PIPE,text=True)
minimum = float("inf")
count = 0
for path in sorted(p for p in zones.rglob("*") if p.is_file()):
    data=path.read_bytes()
    if data[:4]!=b"TZif": continue
    count+=1
    counts=lambda p: struct.unpack_from(">6I", data, p+20)
    g,z,l,n,k,c=counts(0)
    header=44+g+z+8*l+5*n+6*k+c
    modern=data[4]!=0
    g,z,l,n,k,c=counts(header if modern else 0)
    transitions=struct.unpack_from(">"+str(n)+("q" if modern else "i"),data,(header if modern else 0)+44)
    for x,y in zip(transitions,transitions[1:]): minimum=min(minimum,y-x)
    with path.open("rb") as f:
        z = zoneinfo.ZoneInfo.from_file(f)
    def offset(t):
        local=dt.datetime.fromtimestamp(t,z)
        return None if local.tzname()=='-00' else int(local.utcoffset().total_seconds())
    a = int(dt.datetime(1880, 1, 1, tzinfo=dt.timezone.utc).timestamp())
    end = int(dt.datetime(2151, 1, 1, tzinfo=dt.timezone.utc).timestamp())
    rows, prev = [], offset(a)
    for b in range(a + 7 * 86400, end, 7 * 86400):
        now = offset(b)
        if prev != now:
            lo, hi = a, b
            while hi-lo>1:
                mid=(lo+hi)//2
                if offset(mid)==prev: lo=mid
                else: hi=mid
            rows.extend([[lo,prev],[hi,now]])
        rows.append([b,now])
        a, prev = b, now
    for t in transitions:
        if -2840140800 < t < end: rows.extend([[t-1,offset(t-1)],[t,offset(t)]])
    proc.stdin.write(json.dumps([str(path),rows])+"\n")
proc.stdin.close()
if proc.wait(): raise SystemExit(1)
print(count,"zones; minimum explicit transition spacing",minimum,"seconds")
if minimum<=2*86400: raise ValueError("Civil-day two-day transition assumption requires review")
