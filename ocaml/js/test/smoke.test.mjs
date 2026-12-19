import assert from 'node:assert/strict';
import { test } from 'node:test';
import { turn } from '../dist/numerics.js';

test('melange pipeline builds and loads', () => assert.equal(turn, 360));
