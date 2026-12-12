"""Generate mean-of-date reference charts using pyswisseph 2.10.3.2 and Moshier."""
import json
from pathlib import Path
import swisseph as s

rows = []
for name, birth in [
    ('Ulm', [1879,3,14,11,30,0,.667,48.4,10]),
    ('London', [1926,4,21,2,40,0,1,51.5,-.167]),
    ('J2000', [2000,1,1,12,0,0,0,0,0]),
    ('Southern polar night', [2020,6,21,0,0,0,12,-78,165]),
]:
    y,m,d,h,mi,sec,tz,lat,lon=birth
    ut=s.julday(y,m,d,h+mi/60+sec/3600-tz)
    dt=s.deltat(ut)*86400
    tt=ut+dt/86400
    flags=s.FLG_MOSEPH | s.FLG_NONUT | s.FLG_SPEED
    positions=[s.calc(tt,k,flags)[0] for k in range(10)]
    eps=s.calc(tt,s.ECL_NUT)[0][1]
    # NONUT selects mean sidereal rotation and mean obliquity.
    cusps,angles=s.houses_ex(ut,lat,lon,b'O' if abs(lat)>=90-eps else b'P',s.FLG_NONUT)
    s.set_topo(lon,lat,0)
    sun=s.calc(tt,s.SUN,s.FLG_MOSEPH | s.FLG_TOPOCTR | s.FLG_EQUATORIAL)[0]
    altitude=s.azalt(ut,s.EQU2HOR,(lon,lat,0),0,0,sun[:3])[1]  # geometric, no refraction
    rows.append(dict(name=name,birth=birth,ut=ut,deltaT=dt,positions=positions,cusps=cusps,sunAltitude=altitude))
Path(__file__).with_name('swiss.json').write_text(json.dumps(rows,indent=2)+'\n')
