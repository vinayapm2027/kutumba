import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { prepareReport, verify } from './run-ios-tests.mjs';

const source = readFileSync('integration_test/continuity_test.dart', 'utf8');
const cases = [...source.matchAll(/testWidgets\(\s*'([^']+)'/g)].map(m => m[1]);

test('hand off the launch ID through a fresh app sandbox without environment variables', t => {
  const container = mkdtempSync(join(tmpdir(), 'ios-report-'));
  t.after(() => rmSync(container, { recursive: true }));
  const report = prepareReport(container, 'current');
  assert.equal(readFileSync(join(container, 'tmp', 'kutumba-run.txt'), 'utf8'), 'current');
  assert.equal(report, join(container, 'tmp', 'kutumba-test.json'));
  assert.throws(() => prepareReport(container, 'duplicate'), { code: 'EEXIST' });
});

function completed() {
  return {
    run: 'current', phase: 'finished', passed: true,
    results: Object.fromEntries(cases.map(name => [name, 'success'])),
  };
}

test('accept a complete report from this launch for the actual continuity tests', () => {
  assert.equal(cases.length, 4);
  assert.deepEqual(verify(completed(), 'current'), cases);
});

test('reject missing, skipped and failed cases even if the summary says success', () => {
  for (const name of cases) {
    for (const state of [undefined, 'skipped', 'failure']) {
      const report = completed();
      report.results[name] = state;
      assert.throws(() => verify(report, 'current'));
    }
  }
});

test('reject stale, incomplete or unsuccessful runs', () => {
  for (const patch of [{ run: 'old' }, { phase: 'started' }, { passed: false }, { results: {} }]) {
    assert.throws(() => verify({ ...completed(), ...patch }, 'current'));
  }
});
