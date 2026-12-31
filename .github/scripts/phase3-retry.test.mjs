import assert from 'node:assert/strict';
import test from 'node:test';
import { base, check } from './phase3-retry.mjs';

const repo = 'example/kutumba';
const sha = 'a'.repeat(40);
const controller = '/actions/workflows/phase3-retry.yml';
const disable = controller + '/disable';
const sim = '/actions/workflows/trial.yml/dispatches';
const phone = '/actions/workflows/iphone.yml/dispatches';
function fixture() {
  const head = { sha, parents: [{ sha: base }],
    files: ['workflows/phase3-retry.yml', 'scripts/phase3-retry.mjs', 'scripts/phase3-retry.test.mjs']
      .map(name => ({ filename: '.github/' + name, status: 'added' })),
    commit: { committer: { date: new Date(0).toISOString() } },
  };
  const runs = [1, 2].map(id => ({ id, status: 'completed', head_sha: id === 1 ? sha : base,
    head_repository: { full_name: repo }, head_branch: 'main', event: 'workflow_dispatch' }));
  const jobs = ['trial','iphone'].map(path => ({ labels: ['macos-26'],
    status: 'completed', conclusion: 'success',
    steps: (path === 'trial' ? [
      'Build for iOS Simulator',
      'Launch on an iPhone 15 simulator',
      'Exercise native storage, emergency view and local TLS on iOS',
    ] : [
      'Build the release app for a physical iPhone without signing',
      'Verify device build and package the unsigned trial',
    ]).map(name => ({ name, conclusion: 'success' })),
  }));
  const artifact = { name: 'iphone-arm64-unsigned', size_in_bytes: 345, expired: false };
  const writes = [];
  const api = async (path, method = 'GET', body) => {
    if (method !== 'GET') { writes.push([path,method,body]); return; }
    if (path === controller) return { state: 'active' };
    if (path === '/commits/main') return head;
    if (path.startsWith('/actions/workflows/trial.yml/runs?')) return { workflow_runs: [runs[0]] };
    if (path.startsWith('/actions/workflows/iphone.yml/runs?')) return { workflow_runs: [runs[1]] };
    if (path.startsWith('/actions/runs/1/jobs?')) return { jobs: [jobs[0]] };
    if (path.startsWith('/actions/runs/2/jobs?')) return { jobs: [jobs[1]] };
    if (path === '/actions/runs/2/artifacts') return { artifacts: [artifact] };
    assert.fail('Unexpected ' + path);
  };
  return { head, runs, jobs, artifact, writes, run: (event = 'schedule', clock = () => 1) =>
    check(api, repo, sha, event, clock) };
}

test('both passes must include the right steps and unexpired device artifact', async () => {
  const f = fixture();
  const result = await f.run('workflow_run');
  assert.deepEqual(f.writes, [[disable, 'PUT', undefined]]);
  assert.ok(result.join(' ').includes('Both checks passed.'));
  assert.ok(result.join(' ').includes('actions/runs/2'));
});
test('missing or expired IPA dispatches only the phone job', async () => {
  for (const change of [{ expired: true }, { name: 'ios-launch' }, { size_in_bytes: 0 }]) {
    const f = fixture();
    Object.assign(f.artifact, change);
    await f.run();
    assert.deepEqual(f.writes, [[phone, 'POST', { ref: 'main', inputs: { mac: 'macos-15-intel' } }]]);
  }
});
test('Linux, stale, fork, skipped and incomplete simulator passes cannot finish', async () => {
  for (const change of [
    f => { f.jobs[0].labels = ['ubuntu-latest']; },
    f => { f.runs[0].head_sha = 'other'; },
    f => { f.runs[0].head_repository.full_name = 'other/project'; },
    f => { f.runs[0].event = 'pull_request'; },
    f => { f.jobs[0].steps[2].conclusion = 'skipped'; },
    f => { f.jobs[0].steps.pop(); },
  ]) {
    const f = fixture();
    change(f);
    await f.run();
    assert.deepEqual(f.writes, [[sim, 'POST', { ref: 'main', inputs: { mac: 'macos-15-intel', ios_only: true } }]]);
  }
});
test('pending jobs suppress duplicates and completion events cannot loop', async () => {
  const f = fixture();
  f.runs[0].status = 'queued';
  f.runs[1].status = 'in_progress';
  await f.run();
  f.runs.forEach(r => { r.status = 'completed'; });
  f.jobs.forEach(j => { j.conclusion = 'cancelled'; delete j.steps; });
  await f.run('workflow_run');
  assert.deepEqual(f.writes, []);
  await f.run('push');
  assert.deepEqual(f.writes.map(w => w[0]), [phone]);
  await f.run();
  assert.deepEqual(f.writes.map(w => w[0]), [phone, sim, phone]);
});
test('changed scope or expiry stops retries even if a check is missing', async () => {
  for (const cause of ['revision', 'files', 'time', 'duringCheck']) {
    const f = fixture();
    f.jobs[1].conclusion = 'failure';
    if (cause === 'revision') f.head.parents[0].sha = 'other';
    if (cause === 'files') f.head.files[0].filename = 'lib/main.dart';
    let calls = 0;
    await f.run('schedule', () => cause === 'time' || (cause === 'duringCheck' && ++calls >= 3) ? 86400000 : 10);
    assert.deepEqual(f.writes, [[disable, 'PUT', undefined]]);
  }
});
