import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { updateBranches } from './update-branches.mjs';

// Update PRs: one source = one fixed branch = one PR. A newer run force-updates
// that branch, so yesterday's PR for the same source is replaced, never kept
// beside today's. Scheduled updaters run daily; audits are not updaters.
const workflowsDir = new URL('../.github/workflows/', import.meta.url);
const updaters = readdirSync(workflowsDir)
  .filter(name => name.endsWith('.yml'))
  .map(name => ({ name, text: readFileSync(new URL(name, workflowsDir), 'utf8') }))
  .filter(({ text }) => text.includes('peter-evans/create-pull-request@'));

test('each updater owns exactly one fixed, known update branch', () => {
  const owned = updaters.map(({ name, text }) => {
    const branches = [...text.matchAll(/^\s+branch:\s*(\S+)\s*$/gm)].map(m => m[1]);
    assert.equal(branches.length, 1, `${name}: one create-pull-request branch`);
    assert.ok(updateBranches.includes(branches[0]), `${name}: ${branches[0]} is registered`);
    assert.match(text, /^\s+delete-branch:\s*true\s*$/m, `${name}: closes the PR when the diff disappears`);
    return branches[0];
  });
  assert.deepEqual([...owned].sort(), [...updateBranches].sort());
});

test('scheduled updaters run daily', () => {
  for (const { name, text } of updaters) {
    for (const [, cron] of text.matchAll(/^\s+- cron:\s*"([^"]+)"/gm)) {
      assert.match(cron, /^\S+ \S+ \* \* \*$/, `${name}: ${cron} is daily`);
    }
  }
});

// GITHUB_TOKEN-created PRs leave their pull_request checks waiting for approval
// (action_required), which blocks auto-merge. The HoshuHoo App token does not.
test('updaters open signed PRs with the App token and enable auto-merge', () => {
  for (const { name, text } of updaters) {
    assert.match(text, /^\s+environment:\s*hoshuhoo\s*$/m, `${name}: App key is scoped to the hoshuhoo environment`);
    assert.match(text, /uses: actions\/create-github-app-token@[0-9a-f]{40} /, `${name}: mints an App token`);
    assert.match(text, /^\s+token:\s*\$\{\{ steps\.app\.outputs\.token \}\}\s*$/m, `${name}: create-pull-request uses the App token`);
    assert.match(text, /^\s+sign-commits:\s*true\s*$/m, `${name}: signed commits for the ruleset`);
    assert.match(text, /gh pr merge "\$PR_NUMBER" --auto --squash/, `${name}: enables auto-merge`);
    assert.doesNotMatch(text, /actions: write/, `${name}: no workflow dispatch needed`);
  }
});
