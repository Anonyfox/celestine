import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { test } from 'node:test';
import { turn } from '../dist/numerics.js';

test('melange pipeline builds and loads', () => assert.equal(turn, 360));

// The comparisons against main (celestine@0.9.0, the last TypeScript release) skip per test when
// it is absent; this makes its absence a failure instead of a silent skip.
test('main baseline installed (devDependency celestine-main)', () =>
  assert.ok(
    existsSync(resolve(import.meta.dirname, '../../../node_modules/celestine-main/dist/index.js')),
  ));
