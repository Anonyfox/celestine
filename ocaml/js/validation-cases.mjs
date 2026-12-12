// Expected outcomes come from the case definitions, independently of all three validators.
const count = 1024;
const invalid = (date, changes, ...errors) => ({ date: { ...date, ...changes }, errors });
const rows = Array.from({ length: count }, (_, i) => {
  const year = 1800 + i % 227;
  const month = 1 + i % 12;
  const lengths = [31, year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0) ? 29 : 28,
    31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return { year, month, day: 1 + i % lengths[month - 1], hour: i % 24, minute: i % 60,
    second: (i % 590) / 10, timezone: i % 3 ? (i % 25 - 12) / 2 : undefined };
});

export const cases = {
  valid: rows.map(date => ({ date, errors: [] })),
  invalidSecond: rows.map((d, i) => invalid(d, { second: 60 + i % 60 },
    `Second must be between 0 and 59, got ${60 + i % 60}`)),
  invalidDate: rows.map((d, i) => {
    switch (i % 4) {
      case 0: return invalid(d, { month: 13 }, 'Month must be between 1 and 12, got 13');
      case 1: return invalid(d, { day: 0 }, 'Day must be at least 1, got 0');
      case 2: return invalid(d, { month: 4, day: 31 }, `Invalid day: April 31 doesn't exist in ${d.year}`);
      default: return invalid(d, { year: 1900, month: 2, day: 29 }, "Invalid day: February 29 doesn't exist in 1900");
    }
  }),
  multiple: rows.map((d, i) => invalid(d, { month: 13, hour: 24 + i % 3, second: -1, timezone: 15 },
    'Month must be between 1 and 12, got 13', `Hour must be between 0 and 23, got ${24 + i % 3}`,
    'Second must be between 0 and 59, got -1', 'Unusual timezone offset: 15 (expected -12 to +14)')),
  // The same four fields fail with distinct, non-boundary magnitudes.
  multipleWide: rows.map((d, i) => {
    const sign = i % 2 ? 1 : -1;
    const month = sign * (20 + i);
    const hour = sign * (25.25 + i);
    const second = sign * (61.5 + i);
    const timezone = sign * (16.25 + i);
    return invalid(d, { month, hour, second, timezone },
      `Month must be between 1 and 12, got ${month}`,
      `Hour must be between 0 and 23, got ${hour}`,
      `Second must be between 0 and 59, got ${second}`,
      `Unusual timezone offset: ${timezone} (expected -12 to +14)`);
  }),
  // General binary64 conversion, outside the exact-hundredths fast path.
  longDecimal: rows.map((d, i) => {
    const hour = -(i + 1) * Math.PI;
    return invalid(d, { hour }, `Hour must be between 0 and 23, got ${hour}`);
  }),
};

export const strictCases = [
  ...['year', 'month', 'day'].flatMap(key => [1.5, NaN].map(value => {
    const errors = [`${key} must be an integer, got ${value}`];
    if (key === 'month' && Number.isNaN(value)) errors.unshift('Month must be between 1 and 12, got NaN');
    return invalid(rows[0], { [key]: value }, ...errors);
  })),
  invalid(rows[0], { hour: NaN }, 'Hour must be between 0 and 23, got NaN'),
  invalid(rows[0], { minute: NaN }, 'Minute must be between 0 and 59, got NaN'),
  invalid(rows[0], { second: NaN }, 'Second must be between 0 and 59, got NaN'),
  invalid(rows[0], { timezone: NaN }, 'Unusual timezone offset: NaN (expected -12 to +14)'),
];

// UTC month lengths are independent of both implementations. One Gregorian
// cycle includes every leap rule and every placement of a century boundary.
export function checkCalendarCycle(validate) {
  let accepted = 0;
  let checked = 0;
  for (let year = 1600; year < 2000; year++) {
    for (let month = 1; month <= 12; month++) {
      const last = new Date(Date.UTC(year, month, 0)).getUTCDate();
      for (let day = 0; day <= 32; day++) {
        const { valid } = validate({ year, month, day, hour: 0, minute: 0, second: 0 });
        if (valid !== (day >= 1 && day <= last)) throw new Error(`Incorrect decision for ${year}-${month}-${day}`);
        accepted += Number(valid);
        checked++;
      }
    }
  }
  return { accepted, checked };
}

// Native fixtures use empty columns for omitted offsets and one column per diagnostic.
export function nativeInput(rows) {
  return rows.map(({ date: d, errors }) =>
    [d.year, d.month, d.day, d.hour, d.minute, d.second, d.timezone ?? '', ...errors].join('\t')).join('\n');
}
