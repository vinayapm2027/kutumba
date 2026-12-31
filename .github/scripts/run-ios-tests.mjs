import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { setTimeout as wait } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';

const required = [
  'Save, reopen from native storage and read the emergency statement',
  'Exchange the bundled image between two TLS sessions on this device',
  'Protect a manual deposit and reject modified local data',
  'Reopen an encrypted handoff and restore into separate device storage',
  'Read new English loan and fund images through the native offline reader',
];

export function verify(report, run) {
  if (report.run !== run || report.phase !== 'finished') {
    throw new Error('Missing a completed report for this launch.');
  }
  for (const name of required) {
    if (report.results?.[name] !== 'success') {
      throw new Error(name + ': ' + (report.results?.[name] ?? 'missing result'));
    }
  }
  if (report.passed !== true || Object.values(report.results).some(r => r !== 'success')) {
    throw new Error('The integration suite reported a failure.');
  }
  return Object.keys(report.results);
}

export function prepareReport(container, run) {
  const directory = join(container, 'tmp');
  mkdirSync(directory, { recursive: true });
  writeFileSync(join(directory, 'kutumba-run.txt'), run, { flag: 'wx' });
  return join(directory, 'kutumba-test.json');
}

async function runTests(device, app) {
  if (!device || !app) throw new Error('Expected a simulator UDID and a test app.');
  const run = randomUUID();
  const command = (bin, args) => execFileSync(bin, args, {
    encoding: 'utf8', timeout: 90000,
  }).trim();
  const sim = (action, ...args) => command('xcrun', ['simctl', action, device, ...args]);
  const id = command('/usr/libexec/PlistBuddy', ['-c', 'Print :CFBundleIdentifier', join(app, 'Info.plist')]);
  // The smoke launch installed the normal app. Give this run a clean store.
  sim('uninstall', id);
  sim('install', app);
  const container = sim('get_app_container', id, 'data');
  const reportPath = prepareReport(container, run);
  console.log('Launching integration suite on the iPhone 15 simulator.');
  console.log(sim('launch', id));
  let started = false;
  let ready = false;
  try {
    const deadline = Date.now() + 180000;
    while (Date.now() < deadline) {
      if (existsSync(reportPath)) {
        const report = JSON.parse(readFileSync(reportPath, 'utf8'));
        if (report.phase === 'finished') {
          for (const name of verify(report, run)) console.log('PASS', name);
          return;
        }
        if (report.run === run && report.phase === 'ready' && !ready) {
          console.log('Simulator accessibility bridge active before the first test.');
          ready = true;
          started = true;
        }
        if (report.run === run && report.phase === 'started' && !started) {
          console.log('Flutter integration binding started. Waiting for the integration tests.');
          started = true;
        }
      }
      await wait(1000);
    }
    throw new Error(started ? 'Suite did not finish in 180s.' : 'No startup report from the test app in 180s.');
  } catch (error) {
    try { sim('io', 'screenshot', 'ios-failure.png'); } catch { /* Preserve the test failure. */ }
    try {
      const diagnostic = sim('spawn', 'log', 'show', '--last', '4m', '--style', 'compact',
        '--predicate', 'process == "Runner" AND eventMessage CONTAINS[c] "flutter"');
      console.error(diagnostic.split('\n').filter(line => /exception|error|ios_runner.dart/i.test(line)).slice(-20).join('\n'));
    } catch { /* The screenshot and original exception are still useful. */ }
    throw error;
  } finally {
    try { sim('terminate', id); } catch { /* The app may already have exited. */ }
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  await runTests(...process.argv.slice(2));
}
