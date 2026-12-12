import { toJulianCenturies, fromJulianCenturies } from 'celestine/time';
const jd: number = fromJulianCenturies(toJulianCenturies(2451545));
// @ts-expect-error Julian date must be numeric
toJulianCenturies(String(jd));

import { asTT, asUT, julianDate, toUT, toTT, greenwichMeanSiderealTime } from 'celestine/time';
const ut = julianDate(2000, 1, 1, 12);
const tt = toTT(ut);
greenwichMeanSiderealTime(toUT(tt));
toUT(asTT(2451545));
toTT(asUT(2451545));
// @ts-expect-error Sidereal time uses Earth rotation (UT).
greenwichMeanSiderealTime(tt);
// @ts-expect-error TT cannot be converted to TT again.
toTT(tt);
// @ts-expect-error The input scale of an external number must be explicit.
toUT(2451545);

import { getSunPosition, getMercuryPosition, atTT } from 'celestine/ephemeris';
getSunPosition(tt);
getMercuryPosition(tt, { includeSpeed: false });
atTT(tt).mercury();
// @ts-expect-error Earth observation requires TT, not civil UT.
getMercuryPosition(ut);
// @ts-expect-error External JD needs an explicit time scale.
getSunPosition(2451545);

import { getAllPositions, CelestialBody, getPosition, getPallasPosition } from 'celestine/ephemeris';
getAllPositions(tt, [CelestialBody.Moon, CelestialBody.TrueLilith]);
getPosition('Ceres',tt);
// @ts-expect-error All bodies require a TT date.
getPosition('Vesta',ut);

getPallasPosition(tt);
// @ts-expect-error The fitted model also requires TT.
getPallasPosition(ut);

import { findEclipses, findStations } from 'celestine/events';
import { chartSnapshot } from 'celestine/chart';
import { getProgressedPositions } from 'celestine/progressions';
import { signName } from 'celestine/zodiac';
findEclipses(tt,tt);
findStations('Venus',tt,tt);
signName(chartSnapshot(ut,{latitude:45,longitude:10}).angles.ascendant);
getProgressedPositions('Minor',ut,ut,['Pallas']);
// @ts-expect-error Progression dates are symbolic civil dates.
getProgressedPositions('Minor',tt,tt,['Pallas']);
// @ts-expect-error Event bounds require dynamical time.
findStations('Mars',ut,ut);
import {calculateHouses,getHousePosition} from 'celestine/houses';
import {getBodyHouse} from 'celestine/chart';
const division=calculateHouses(ut,{latitude:70,longitude:10},'whole-sign');
getHousePosition(division,30);
getBodyHouse(division,'Vesta',tt);
// @ts-expect-error House rotation requires UT.
calculateHouses(tt,{latitude:70,longitude:10});
// @ts-expect-error Transit ephemeris takes TT.
getBodyHouse(division,'Mars',ut);
import {aspects as aspectModule} from 'celestine';
import {findAspectsBetween} from 'celestine/aspects';
const hits=findAspectsBetween([{name:'Sun',longitude:0}],[{name:'ASC',longitude:90}],{aspectTypes:[aspectModule.AspectType.Square]});
const evidence:string[]|undefined=aspectModule.findPatterns(hits)[0]?.bodies;
// @ts-expect-error Aspect types are the published string literals.
findAspectsBetween([],[],{aspectTypes:['Square']});
import {resolveInstant} from 'celestine/time';
import {housesAtInstant,cuspWidth} from 'celestine/houses';
import {observerAtInstant} from 'celestine/ephemeris';
import {aspectMatcher,indexAspects} from 'celestine/aspects';
import {eclipticToZodiac,getPlanetaryDignity} from 'celestine/zodiac';
const instant=resolveInstant(ut, u=>u===ut?60:0);
const natalSite={latitude:45,longitude:10};
cuspWidth(housesAtInstant(instant,natalSite),1);
observerAtInstant(instant,natalSite)('Moon');
getPlanetaryDignity('Mars',eclipticToZodiac(180).sign);
indexAspects(aspectMatcher().within([])).byBody.get('Sun');
// @ts-expect-error A TT epoch cannot be resolved as civil UT.
resolveInstant(tt);

import {calculateChart as natalChart} from 'celestine/chart';
const natal = natalChart({year:2000,month:1,day:1,hour:12,minute:0,timezone:0,latitude:0,longitude:0},{houseSystem:'placidus',includeNodes:'both'});
const natalAsc:string = natal.angles.ascendant.formatted;
const natalPlanet:string = natal.planets[0].signName;

import {findAspectTimes, findAspectPasses} from 'celestine/events';
findAspectTimes({ moving: 'Moon', target: 'Sun', aspect: 'square' }, {start: tt, end: tt});
findAspectPasses([{moving:'Mercury',target:{longitude:24},aspect:0,orb:2}], {start:tt,end:tt});
// @ts-expect-error Event interval endpoints are terrestrial time.
findAspectTimes({ moving: 'Moon', target: 'Sun', aspect: 0 }, {start: ut, end: tt});

import {calculateProgression, prepareProgression} from 'celestine/progressions';
import {findProgressedAspectTimes} from 'celestine/events';
calculateProgression(ut,ut,natalSite).planets[0].position.degreesPerTargetDay;
prepareProgression(ut,natalSite,{angleMethod:'symbolic-time'})(ut).angles.ascendant;
findProgressedAspectTimes('Secondary',ut,{moving:'Moon',target:'Sun',aspect:90},{start:ut,end:ut});
// @ts-expect-error Progression searches take an interval in target UT.
findProgressedAspectTimes('SolarArc',ut,{moving:'Venus',target:{longitude:12},aspect:0},{start:tt,end:ut});

import {localDayToUT,zoneFromTZif} from 'celestine/time';
import {findAscendantSigns,getSignsDuring,findVoidOfCourseMoon} from 'celestine/events';
const local=localDayToUT({year:2026,month:3,day:29}, 'Europe/Berlin');
const bounds=[toTT(local.startJD),toTT(local.endJD)] as const;
findAscendantSigns(...bounds,52.52,13.405);
getSignsDuring(...bounds,{bodies:['Mercury']})[0]?.spans;
findVoidOfCourseMoon(...bounds)[0]?.lastAspect?.jd;
const decodeZone: (bytes: Uint8Array) => (t:number)=>number = zoneFromTZif;
// @ts-expect-error Event interval boundaries are TT.
getSignsDuring(local.startJD,local.endJD);

import {targetDate} from 'celestine/progressions';
import {
  findProgressedSignIngresses, findProgressedLunarPhases, getRetrogradeProgress,
} from 'celestine/events';
const targetUT = targetDate('Secondary',ut,toUT(tt));
findProgressedSignIngresses('Secondary',ut,'Moon',{start:ut,end:targetUT});
findProgressedLunarPhases('SolarArc',ut,{start:ut,end:targetUT});
getRetrogradeProgress('Mercury',tt);
if(false) {
  // @ts-expect-error Inverse progression mapping accepts symbolic UT.
  targetDate('Secondary',ut,tt);
  // @ts-expect-error Progressed event windows take target UT, not symbolic TT.
  findProgressedSignIngresses('Secondary',ut,'Moon',{start:tt,end:targetUT});
}

import {findAltitudeCrossings, findMeridianPassages} from 'celestine/events';
findAltitudeCrossings('Sun', natalSite, ...bounds, 'civil').initial;
findAltitudeCrossings('Moon', natalSite, ...bounds, 'moonrise').events[0]?.jdUT;
findMeridianPassages('Venus', natalSite, ...bounds)[0]?.kind;
if (false) {
  // @ts-expect-error The Moon has no solar twilight convention.
  findAltitudeCrossings('Moon', natalSite, ...bounds, 'civil');
  // @ts-expect-error Distance-free lunar points have no physical passage.
  findMeridianPassages('Lilith', natalSite, ...bounds);
  // @ts-expect-error Civil UT bounds must be converted to TT.
  findAltitudeCrossings('Sun', natalSite, local.startJD, local.endJD);
}

import { angularSeparation } from 'celestine/ephemeris';
import { findClosestApproaches, findLunarOccultations } from 'celestine/events';
import { asTT as pairTT, asUT as pairUT } from 'celestine/time';
const pairSite = { latitude: 51.4779, longitude: 0 };
angularSeparation('Moon', 'Mars', pairTT(2459921.5), pairSite);
findClosestApproaches('Moon', 'Mars', pairTT(2459921.5), pairTT(2459922.5));
findLunarOccultations('Mars', pairSite, pairTT(2459921.5), pairTT(2459922.5));
// @ts-expect-error An observer's UT instant must first be converted to TT.
angularSeparation('Moon', 'Mars', pairUT(2459921.5));
// @ts-expect-error A node has no physical disk.
findLunarOccultations('NorthNode', pairSite, pairTT(0), pairTT(1));

import { transitsAt } from 'celestine/chart';
transitsAt(natal, tt, { bodies: ['Mars'], aspects: { aspectTypes: ['opposition'] } }).moving[0].house;
// @ts-expect-error transit epochs use Terrestrial Time
transitsAt(natal, ut);

import { findProgressedAngleIngresses, findProgressedAngleAspectTimes, type ProgressedAngleQuery } from 'celestine/events';
const axisQuery: ProgressedAngleQuery = {latitude: 78, longitude: 18, axis: 'ascendant', angleMethod: 'symbolic-time'};
const axisInterval = {start: ut, end: ut};
findProgressedAngleIngresses('Secondary', ut, axisQuery, axisInterval)[0].sign;
findProgressedAngleAspectTimes('Minor', ut, {...axisQuery, natalLongitude: 15, aspect: 'square'}, axisInterval)[0].symbolicTT;
// @ts-expect-error Progressed angle windows use target UT.
findProgressedAngleIngresses('Minor', ut, axisQuery, {start: tt, end: tt});
