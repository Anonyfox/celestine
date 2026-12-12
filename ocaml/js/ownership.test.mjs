import assert from 'node:assert/strict';
import test from 'node:test';
import { detectAspect } from 'celestine/aspects';
import { housesFromSidereal, getHousePosition } from 'celestine/houses';
import { degreeInSign, signName } from 'celestine/zodiac';

test('zodiac, aspects and houses agree on both sides of the Aries cusp', () => {
  const ring = housesFromSidereal(270, 0, 23.5, 'whole-sign');
  assert.equal(ring.cusps[0], 0);
  for (const [longitude, sign, degree, house] of [
    [-Number.MIN_VALUE, 'Pisces', 29.999999999999996, 12],
    [0, 'Aries', 0, 1],
    [Number.MIN_VALUE, 'Aries', Number.MIN_VALUE, 1],
  ]) {
    assert.equal(signName(longitude), sign);
    assert.equal(degreeInSign(longitude), degree);
    assert.equal(getHousePosition(ring, longitude), house);
    const aspect = detectAspect({ name: 'A', longitude }, { name: 'B', longitude: 0 });
    assert.equal(aspect.type, 'conjunction');
    assert.equal(aspect.isOutOfSign, sign !== 'Aries');
  }
});
