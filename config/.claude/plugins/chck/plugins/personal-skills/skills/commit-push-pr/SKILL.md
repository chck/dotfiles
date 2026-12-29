---
name: commit-push-pr
description: Commit the requested changes, push the feature branch and open or reuse a GitHub pull request.
disable-model-invocation: true
---
Check repository instructions, current branch, upstream, base and working
tree. Stop on a shared default branch, detached HEAD or ambiguous target.
Review both staged and unstaged changes and existing commits against the
base. Keep unrelated changes out. Check for secrets and private identifiers.
Run the repository's verification steps before publishing.

Follow the adjacent commit skill's message and co-author conventions for
pending changes. Reuse existing commits when the working tree is clean.
Push the feature branch with upstream tracking, never force. Check for an
existing pull request with the same head and base and return its URL if open.
Check visibility with `gh repo view --json visibility`. For a public repository
keep private names, links and local details out of the title and body.
Use `gh pr create` with an explicit base, head, concise summary and actual
test results. Follow the repository's post-create hooks. Return the PR URL.
Do not merge.
