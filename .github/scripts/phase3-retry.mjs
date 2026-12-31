import { appendFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

// One trial only. Refuse any later app revision or a modified controller.
export const base = '99cd3da344e9464e7a75729cc2bde14c31a5f409';
const controller = '/actions/workflows/phase3-retry.yml';
const scope = new Set([
  '.github/workflows/phase3-retry.yml',
  '.github/scripts/phase3-retry.mjs',
  '.github/scripts/phase3-retry.test.mjs',
]);
const macs = ['macos-15-intel', 'macos-26', 'macos-15'];
const suites = [
  { title: 'Simulator', path: 'trial.yml', steps: [
    'Build for iOS Simulator',
    'Launch on an iPhone 15 simulator',
    'Exercise native storage, emergency view and local TLS on iOS',
  ] },
  { title: 'iPhone package', path: 'iphone.yml', steps: [
    'Build the release app for a physical iPhone without signing',
    'Verify device build and package the unsigned trial',
  ], artifact: 'iphone-arm64-unsigned' },
];

export async function check(api, repo, sha, event, now = Date.now) {
  const result = [];
  const stop = async reason => {
    await api(controller + '/disable', 'PUT');
    return [...result, reason + ' Retries disabled.'];
  };
  if ((await api(controller)).state !== 'active') return ['Already stopped.'];
  const head = await api('/commits/main');
  if (head.sha !== sha) return ['Ignoring an outdated event.'];
  if (head.parents?.length !== 1 || head.parents[0].sha !== base ||
      head.files?.length !== scope.size ||
      !head.files.every(f => scope.has(f.filename) && f.status === 'added')) {
    return stop('The Phase 3 revision has changed.');
  }
  const start = Date.parse(head.commit.committer.date);
  const until = start + 24 * 60 * 60 * 1000;
  if (!Number.isFinite(start) || now() < start) return stop('Invalid start time.');
  result.push('Phase 3 window ends ' + new Date(until).toISOString() + '.');
  const ready = [];
  let completed = 0;
  for (const suite of suites) {
    const path = '/actions/workflows/' + suite.path;
    const { workflow_runs } = await api(path + '/runs?branch=main&per_page=100');
    const runs = workflow_runs.filter(r => [base, sha].includes(r.head_sha) &&
      r.head_branch === 'main' && r.head_repository?.full_name === repo &&
      ['push', 'workflow_dispatch'].includes(r.event));
    const link = r => 'https://github.com/' + repo + '/actions/runs/' + r.id;
    let pass;
    let attempts = 0;
    for (const run of runs) {
      if (run.status !== 'completed') continue;
      attempts++;
      const { jobs } = await api('/actions/runs/' + run.id + '/jobs?filter=latest&per_page=100');
      const job = jobs.find(j => j.status === 'completed' && j.conclusion === 'success' &&
        j.labels?.some(label => macs.includes(label)) &&
        suite.steps.every(name => j.steps?.some(s => s.name === name && s.conclusion === 'success')));
      if (!job) continue;
      if (suite.artifact) {
        const { artifacts } = await api('/actions/runs/' + run.id + '/artifacts');
        if (!artifacts.some(a => a.name === suite.artifact && !a.expired && a.size_in_bytes > 0)) continue;
      }
      pass = run;
      break;
    }
    const active = runs.find(r => r.status !== 'completed');
    if (pass) {
      completed++;
      result.push('[' + suite.title + ' passed](' + link(pass) + ')');
    } else if (active) {
      result.push('[' + suite.title + ' pending](' + link(active) + ')');
    } else {
      result.push(suite.title + ' still needed.');
      ready.push({ path, suite, mac: macs[Math.max(0, attempts - 1) % macs.length] });
    }
  }
  if (completed === suites.length) return stop('Both checks passed.');
  if (now() >= until) return stop('Window expired with unfinished checks.');
  // A completion event can stop the schedule but never start another build.
  if (!['push', 'schedule'].includes(event)) return result;
  for (const { path, suite, mac } of ready) {
    // The push already launches Mobile trial automatically.
    if (event === 'push' && !suite.artifact) continue;
    if ((await api('/commits/main')).sha !== sha) return stop('Branch changed.');
    if (now() >= until) return stop('Window expired.');
    const inputs = suite.artifact ? { mac } : { mac, ios_only: true };
    await api(path + '/dispatches', 'POST', { ref: 'main', inputs });
    result.push('Requested ' + suite.title + ' on ' + mac + '.');
  }
  return result;
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const repo = process.env.GITHUB_REPOSITORY;
  const api = async (path, method = 'GET', body) => {
    const response = await fetch('https://api.github.com/repos/' + repo + path, {
      method,
      headers: {
        Accept: 'application/vnd.github+json',
        Authorization: 'Bearer ' + process.env.GH_TOKEN,
        'X-GitHub-Api-Version': '2026-03-10',
      },
      body: body && JSON.stringify(body),
      signal: AbortSignal.timeout(30000),
    });
    if (!response.ok) throw new Error(method + ' ' + path + ' returned ' + response.status);
    if (response.status !== 204) return response.json();
  };
  const rows = await check(api, repo, process.env.GITHUB_SHA, process.env.GITHUB_EVENT_NAME);
  console.log(rows.join('\n'));
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, '## Phase 3 iOS trial\n\n' + rows.join('\n\n') + '\n');
}
