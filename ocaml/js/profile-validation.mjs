// Sample one public validator on the same inputs and with the same consumption as the comparison.
import assert from 'node:assert/strict';
import { cases, nativeInput } from './validation-cases.mjs';
import { validateCalendarDateTime } from 'celestine/time';

const rows = cases[process.argv[2] ?? 'multiple'];
assert.ok(Array.isArray(rows), 'Choose a workload from validation-cases.mjs');
if (process.argv.includes('--rows')) {
  console.log(nativeInput(rows));
} else {
  for (const { date, errors } of rows) {
    assert.deepEqual(validateCalendarDateTime(date), { valid: !errors.length, errors });
  }
  const dates = rows.map(row => row.date);
  let checksum = 0;
  const start = performance.now();
  do {
    for (const date of dates) {
      const result = validateCalendarDateTime(date);
      checksum += Number(result.valid);
      for (const message of result.errors) checksum += message.length;
    }
  } while (performance.now() - start < 5000);
  assert.ok(checksum > 0);
}
