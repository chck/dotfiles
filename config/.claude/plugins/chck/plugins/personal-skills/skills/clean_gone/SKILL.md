---
name: clean_gone
description: Review local branches whose upstream was deleted and safely clean up confirmed branches and worktrees.
disable-model-invocation: true
---
Run `git fetch --prune` for each relevant remote. Stop if fetching fails.
Use `git for-each-ref --format='%(refname:short) %(upstream:track) %(worktreepath)' refs/heads`
with LC_ALL=C and consider only entries marked [gone]. A missing upstream
does not prove a merge.

Exclude the current branch, default branches, locked worktrees, dirty
worktrees (including untracked files), and branches with commits outside
the remote default branch. Show the candidates and skipped reasons.
Ask for confirmation listing the exact branches and worktree paths.
Recheck each branch tip and worktree status before removal. Use
`git worktree remove` for confirmed linked worktrees and `git branch -d`
for remaining confirmed branches. Never force either operation.
Report removals and failures. Leave remote branches untouched.
