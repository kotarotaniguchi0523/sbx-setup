// Fixed branches of the self-hosted updaters (workflows using create-pull-request).
// One source = one branch = one PR; tools/update-branches.test.mjs checks the workflows.
export const updateBranches = [
  'chore/apm-update',
  'chore/pstack-upstream',
  'chore/nix-flake-lock',
  'chore/nix-tools-update',
];
