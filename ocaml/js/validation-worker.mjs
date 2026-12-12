// Each child warms one public function at a monomorphic call site. The parent
// alternates timed batches over IPC. Messaging and comparison are outside the timer.
import assert from 'node:assert/strict';
import { fork, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { pathToFileURL } from 'node:url';
import { performance } from 'node:perf_hooks';
import { cases, strictCases, checkCalendarCycle, nativeInput } from './validation-cases.mjs';

if (process.send) {
  const { validateCalendarDateTime: validate } = await import(process.argv[2]);
  const workloads = {};
  for (const [name, rows] of Object.entries(cases)) {
    for (const { date, errors } of rows) assert.deepEqual(validate(date), { valid: !errors.length, errors });
    workloads[name] = rows.map(r => r.date);
  }
  const mode = process.argv[3] ?? 'length';
  let batch;
  if (mode === 'classify') {
    const { classify, Issue_set } = await import(process.argv[4]);
    const classifyDate = ({ year, month, day, hour, minute, second, timezone }) =>
      Issue_set.to_bits(classify(year, month, day, hour, minute, second, timezone ?? 0)) |
      (Number(!Number.isInteger(year)) << 7) | (Number(!Number.isInteger(month)) << 8) | (Number(!Number.isInteger(day)) << 9);
    const prefixes = ['Month must', 'Day must', 'Invalid day:', 'Hour must', 'Minute must', 'Second must',
      'Unusual timezone', 'year must', 'month must', 'day must'];
    for (const { date, errors } of [...Object.values(cases).flat(), ...strictCases]) {
      let expected = 0;
      for (const message of errors) {
        const bit = prefixes.findIndex(prefix => message.startsWith(prefix));
        assert.ok(bit >= 0);
        expected |= 1 << bit;
      }
      assert.equal(classifyDate(date), expected);
    }
    assert.deepEqual(checkCalendarCycle(date => ({ valid: classifyDate(date) === 0 })),
      { accepted: 146097, checked: 158400 });
    batch = (dates, count) => {
      let sum = 0;
      for (let i = 0; i < count; i++) sum += 1 + classifyDate(dates[i & 1023]);
      return sum;
    };
  } else if (mode === 'characters') {
    batch = (dates, count) => {
      let sum = 0;
      for (let i = 0; i < count; i++) {
        const { valid, errors } = validate(dates[i & 1023]);
        sum += Number(valid);
        for (const s of errors) for (let j = 0; j < s.length; j++) sum += s.charCodeAt(j);
      }
      return sum;
    };
  } else {
    batch = (dates, count) => {
      let sum = 0;
      for (let i = 0; i < count; i++) {
        const { valid, errors } = validate(dates[i & 1023]);
        sum += Number(valid);
        for (const s of errors) sum += s.length;
      }
      return sum;
    };
  }
  process.send(strictCases.filter(({ date }) => !validate(date).valid).length);
  process.on('message', ([name, count]) => {
    if (name === 'cycle') {
      process.send(checkCalendarCycle(validate));
      return;
    }
    const start = performance.now();
    const checksum = batch(workloads[name], count);
    const elapsed = performance.now() - start;
    assert.ok(checksum > 0);
    process.send(elapsed);
  });
} else {
  const children = [];
  function reply(child) {
    return new Promise((resolve, reject) => {
      const cleanup = () => {
        child.off('exit', exit);
        child.off('message', message);
        child.off('error', error);
      };
      const exit = code => error(new Error('Benchmark worker exited with code ' + code));
      const error = cause => { cleanup(); reject(cause); };
      const message = value => { cleanup(); resolve(value); };
      child.once('error', error).once('message', message).once('exit', exit);
    });
  }
  try {
    const rejected = [];
    const mode = process.argv[3] ?? 'length';
    const target = process.argv[4] ? pathToFileURL(process.argv[4]).href : 'celestine/time';
    const entries = mode === 'classify' ? [target] : [pathToFileURL(process.argv[2]).href, target];
    for (const entry of entries) {
      const child = fork(new URL(import.meta.url), [entry, mode, process.argv[5] ?? '']);
      children.push(child);
      rejected.push(await reply(child));
    }
    assert.equal(rejected.at(-1), strictCases.length);
    const sample = (k, name, count) => {
      const result = reply(children[k]);
      children[k].send([name, count]);
      return result;
    };
    const native = spawn(process.argv[6], ['--server', '--' + mode], { stdio: ['pipe', 'pipe', 'inherit'] });
    children.push(native);
    const lines = createInterface({ input: native.stdout })[Symbol.asyncIterator]();
    const names = Object.keys(cases);
    native.stdin.write(names.length + '\n' + Object.values(cases).map(nativeInput).join('\n') + '\n');
    assert.equal((await lines.next()).value, 'ready');
    const nativeIndex = entries.length;
    async function measure(k, group, count) {
      if (k !== nativeIndex) return [await sample(k, names[group], count)];
      native.stdin.write(`${group} ${count}\n`);
      const { value } = await lines.next();
      assert.ok(value, 'Native worker exited during sampling');
      return value.split(' ').map(Number);
    }
    const orders = entries.length === 2
      ? [[0, 1, 2], [2, 1, 0], [1, 2, 0], [0, 2, 1], [2, 0, 1], [1, 0, 2]]
      : [[0, 1], [1, 0]];
    const median = a => {
      const sorted = [...a].sort((a, b) => a - b);
      return (sorted[(sorted.length - 1) >> 1] + sorted[sorted.length >> 1]) / 2;
    };
    const results = {};
    for (const [group, name] of names.entries()) {
      const counts = [], wall = [], cpu = [], bytes = [], ratios = [];
      for (const k of orders[0]) {
        let n = 16384;
        while ((await measure(k, group, n))[0] < 20) n *= 2;
        counts[k] = n;
        wall[k] = [];
      }
      for (let i = 0; i < 18; i++) {
        for (const k of orders[i % orders.length]) {
          const [ms, cpuMs, allocated] = await measure(k, group, counts[k]);
          wall[k].push(ms * 1e6 / counts[k]);
          if (k === nativeIndex) {
            cpu.push(cpuMs * 1e6 / counts[k]);
            bytes.push(allocated / counts[k]);
          }
        }
        if (entries.length === 2) ratios.push(wall[1][i] / wall[0][i]);
      }
      const result = { native: [median(wall[nativeIndex]), median(cpu), median(bytes)] };
      if (entries.length === 1) result.classify = median(wall[0]);
      else {
        ratios.sort((a, b) => a - b);
        Object.assign(result, { main: median(wall[0]), rewrite: median(wall[1]), ratio: median(ratios),
          q25: ratios[4], q75: ratios[13] });
      }
      results[name] = result;
    }
    for (const k of entries.keys()) assert.deepEqual(await sample(k, 'cycle', 0), { accepted: 146097, checked: 158400 });
    console.log(JSON.stringify({ node: process.version, results, rejected }));
  } finally {
    for (const child of children) child.kill();
  }
}
