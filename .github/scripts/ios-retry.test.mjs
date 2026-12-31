import assert from 'node:assert/strict';
import test from 'node:test';
import { reconcile } from './ios-retry.mjs';

const repo = 'example/kutumba';
const head = 'a'.repeat(40);
const controller = '/actions/workflows/ios-retry.yml';
const trial = '/actions/workflows/trial.yml';
const disable = controller + '/disable';
const dispatch = trial + '/dispatches';

function fixture() {
  const run = {
    id: 10, head_sha: head, head_branch: 'main', head_repository: { full_name: repo },
    event: 'workflow_dispatch', status: 'completed',
  };
  const job = {
    id: 20, labels: ['macos-15'], status: 'completed', conclusion: 'success',
    steps: [
      'Build for iOS Simulator',
      'Launch on an iPhone 15 simulator',
      'Exercise native storage, emergency view and local TLS on iOS',
    ].map(name => ({ name, conclusion: 'success' })),
  };
  const writes = [];
  const issues = [];
  const api = async (path, method = 'GET', body) => {
    if (method !== 'GET') {
      writes.push([path, method, body]);
      if (path === '/issues') {
        const issue = { ...body, number: 1, user: { login: 'github-actions[bot]' } };
        issues.push(issue);
        return issue;
      }
      return;
    }
    if (path === controller) return { state: 'active' };
    if (path.startsWith('/issues?')) return issues;
    if (path === '/commits/main') return { sha: head };
    if (path.startsWith(trial + '/runs?')) return { workflow_runs: [run] };
    if (path.startsWith('/actions/runs/10/jobs?filter=latest')) return { jobs: [job] };
    assert.fail('Unexpected request ' + path);
  };
  return { api, job, run, writes, issues, check: event => reconcile(api, repo, event) };
}

test('only a full Mac pass posts a single mention and disables only the retry workflow', async () => {
  const { check, writes, issues } = fixture();
  await check('workflow_run');
  assert.deepEqual(writes.map(([path, method]) => [path, method]),
    [['/issues', 'POST'], [disable, 'PUT']]);
  assert.match(issues[0].body, /^@example /);
  assert.ok(issues[0].body.includes(head));
  assert.ok(issues[0].body.includes('/example/kutumba/actions/runs/10/job/20'));
  // Simulate a failed disable after the issue was created.
  await check('schedule');
  assert.equal(issues.length, 1);
  assert.deepEqual(writes[2], [disable, 'PUT', undefined]);
});

test('the standard macOS 26 fallback requires the same simulator checks', async () => {
  const { check, job, writes } = fixture();
  job.labels = ['macos-26'];
  await check('workflow_run');
  assert.deepEqual(writes.map(([path]) => path), ['/issues', disable]);
});

test('a launch alone, skipped tests, a failed step or Ubuntu never count as success', async () => {
  for (const change of [
    job => job.steps.pop(),
    job => { job.steps[2].conclusion = 'skipped'; },
    job => { job.steps[0].conclusion = 'failure'; },
    job => { job.steps[1].conclusion = 'skipped'; },
    job => { job.labels = ['ubuntu-latest']; },
    job => { job.conclusion = 'failure'; },
  ]) {
    const { check, job, writes } = fixture();
    change(job);
    await check('workflow_run');
    assert.deepEqual(writes, []);
  }
});

test('a fork, pull request, other branch or stale commit cannot report a pass', async () => {
  for (const patch of [
    { head_repository: { full_name: 'another/kutumba' } },
    { event: 'pull_request' }, { head_branch: 'other' }, { head_sha: 'old' },
  ]) {
    const { check, run, writes } = fixture();
    Object.assign(run, patch);
    await check('workflow_run');
    assert.deepEqual(writes, []);
  }
});

test('queued and running trials suppress duplicate builds', async () => {
  for (const status of ['queued', 'in_progress']) {
    const { check, job, run, writes } = fixture();
    job.status = run.status = status;
    job.steps = undefined;
    job.conclusion = null;
    await check('schedule');
    assert.deepEqual(writes, []);
  }
});

test('capacity cancellations wait for the schedule and alternate free Mac runners', async () => {
  for (const [previous, next] of [['macos-15', 'macos-15-intel'], ['macos-15-intel', 'macos-15']]) {
    const { check, job, writes } = fixture();
    job.labels = [previous];
    job.conclusion = 'cancelled';
    job.steps = [];
    await check('workflow_run');
    await check('push');
    assert.deepEqual(writes, []);
    await check('schedule');
    assert.deepEqual(writes, [[dispatch, 'POST', {
      ref: 'main', inputs: { mac: next, ios_only: true },
    }]]);
  }
});

test('the scheduled check recovers a missed success event and ignores spoofed issues', async () => {
  const { check, writes, issues } = fixture();
  issues.push({ user: { login: 'someone' }, body: '<!-- kutumba-ios-trial-passed-v1 -->' });
  await check('schedule');
  assert.deepEqual(writes.map(([path]) => path), ['/issues', disable]);
});

test('if posting fails the next check can recover without disabling notifications', async () => {
  const { api, writes } = fixture();
  await assert.rejects(reconcile((path, ...args) => {
    if (path === '/issues') throw new Error('Unable to post');
    return api(path, ...args);
  }, repo, 'schedule'), /Unable to post/);
  assert.deepEqual(writes, []);
});
