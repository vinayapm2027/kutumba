import { pathToFileURL } from 'node:url';

const arm = 'macos-15';
const intel = 'macos-15-intel';
const marker = '<!-- kutumba-ios-trial-passed-v1 -->';
const controller = '/actions/workflows/ios-retry.yml';
const trial = '/actions/workflows/trial.yml';
const checks = [
  'Build for iOS Simulator',
  'Launch on an iPhone 15 simulator',
  'Exercise native storage, emergency view and local TLS on iOS',
];

function passed(job) {
  return job.status === 'completed' && job.conclusion === 'success' &&
    checks.every(name => job.steps?.some(step =>
      step.name === name && step.conclusion === 'success'));
}

// GitHub serializes all controller events. A bot-authored issue is also a
// receipt if the previous run was interrupted between posting and disabling.
export async function reconcile(api, repo, event) {
  if ((await api(controller)).state !== 'active') return 'Retries already stopped.';
  const issues = await api('/issues?state=all&per_page=100&creator=github-actions%5Bbot%5D');
  const receipt = issues.find(issue => !issue.pull_request &&
    issue.user?.login === 'github-actions[bot]' && issue.body?.includes(marker));
  if (receipt) {
    await api(controller + '/disable', 'PUT');
    return 'Success already reported in #' + receipt.number + '. Retries stopped.';
  }

  const { sha } = await api('/commits/main');
  const { workflow_runs } = await api(trial + '/runs?branch=main&per_page=100');
  const runs = workflow_runs.filter(run => run.head_branch === 'main' &&
    run.head_repository?.full_name === repo &&
    ['push', 'workflow_dispatch'].includes(run.event));
  let lastMac;
  for (const run of runs) {
    if (run.head_sha !== sha) continue;
    const { jobs } = await api('/actions/runs/' + run.id + '/jobs?filter=latest&per_page=100');
    for (const job of jobs) {
      const mac = job.labels?.find(label => label === arm || label === intel || label === 'macos-26');
      if (!mac) continue;
      lastMac ??= mac;
      if (!passed(job)) continue;
      if ((await api('/commits/main')).sha !== sha) return 'Main changed. Waiting for its checks.';
      const url = 'https://github.com/' + repo + '/actions/runs/' + run.id + '/job/' + job.id;
      const issue = await api('/issues', 'POST', {
        title: 'iOS build and iPhone 15 simulator tests passed',
        body: '@' + repo.split('/')[0] + ' The iOS build, iPhone 15 launch and simulator tests ' +
          'for local storage, emergency information and TLS exchange passed on commit ' +
          sha + '.\n\n[View the passing GitHub Actions job](' + url + ')\n\n' + marker,
      });
      await api(controller + '/disable', 'PUT');
      return 'Reported success in #' + issue.number + '. Retries stopped.';
    }
  }

  // Finish events only check for success. They must never start a retry loop.
  if (!['schedule', 'workflow_dispatch'].includes(event)) return 'Checked for success.';
  if (runs.some(run => run.status !== 'completed')) return 'A trial run is still active.';
  if ((await api('/commits/main')).sha !== sha) return 'Main changed. Waiting for its checks.';
  const mac = lastMac === arm ? intel : arm;
  await api(trial + '/dispatches', 'POST', {
    ref: 'main',
    inputs: { mac, ios_only: true },
  });
  return 'Requested iOS checks on ' + mac + '.';
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const repo = process.env.GITHUB_REPOSITORY;
  async function api(path, method = 'GET', body) {
    const response = await fetch('https://api.github.com/repos/' + repo + path, {
      method,
      headers: {
        'Accept': 'application/vnd.github+json',
        'Authorization': 'Bearer ' + process.env.GH_TOKEN,
        'Content-Type': 'application/json',
        'X-GitHub-Api-Version': '2026-03-10',
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(30000),
    });
    if (!response.ok) throw new Error(method + ' ' + path + ' returned ' + response.status);
    if (response.status !== 204) return response.json();
  }
  console.log(await reconcile(api, repo, process.env.GITHUB_EVENT_NAME));
}
