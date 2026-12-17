---
name: pr
description: >-
  Open a GitHub pull request or submit a Phabricator diff for the current change. A new one goes up
  after the code-reviewer has reviewed it, its findings are fixed, and the test and comment
  janitors have been over it; an update to one that is already open goes up without a review unless the
  user asks for one. Use whenever the
  user wants a PR or diff opened, updated, or submitted, in any wording ("open a PR", "put this
  up", "send it for review", "submit a diff"), not only when they type /pr.
argument-hint: '[draft] [review] [extra instructions]'
---

# Open a PR or diff

The user asking for a PR or diff authorizes committing, pushing, and opening it. Every new PR or
diff goes through the review first; do not skip it because the change looks small.

The review runs once, when the PR or diff is opened. An update to one that is already open skips
step 3 unless the user asks for a review (`review` in the argument, or in their words): the review
is slow, and running it on every push costs more than it finds.

Argument: **$ARGUMENTS**

## Repository rules come first

If the repository has its own pr skill (`.claude/skills/pr/` or `.agents/skills/pr/`), follow that
one instead and stop reading this file.

Otherwise read the repository's agent and contribution docs (`AGENTS.md`, `CLAUDE.md`,
`CONTRIBUTING.md`, and anything they point to for source control, commits, or review). They decide
the commit message format, the PR or diff title and body, and how a diff is submitted.

## 1. Pick the destination

- **Phabricator diff**: the repository's docs or source-control instructions say changes go up as
  diffs (typically a Sapling repo). Use the commands they give for committing and submitting; if a
  source-control skill is available, load it before the first `sl` command.
- **GitHub PR**: otherwise, when the repository has a GitHub remote.

If neither fits, ask the user where the change should go.

The checkout's tool (git, or Sapling when `sl root` succeeds) decides the commands in the steps
below, separately from the destination. A Sapling checkout of a GitHub repo commits with Sapling and
opens the PR with the repository's documented submit command (often `sl pr submit`).

Then check whether this is a new PR or diff or an update to an open one:

- GitHub: `gh pr view --json url,body,state` shows the branch's PR. It is an update only when
  `state` is `OPEN`; a merged or closed PR means a new one.
- Phabricator: it is an update when the user is changing the current commit and its message has a
  `Differential Revision:` line. A new commit on top of the stack is a new diff, even when the
  commits under it are already up.

## 2. Commit the change

Commit everything that belongs to the change, including new files, and nothing that doesn't. Leave
unrelated edits in the working tree and say so.

- Git: if on the default branch, create a branch first.
- Sapling: one commit per diff. `sl commit` and `sl amend` skip untracked files, so `sl add` the new
  ones first (`sl status --unknown` lists them). Amend the current commit when the user is updating
  an existing diff; otherwise commit on top of the stack.

## 3. Review and clean up

Skip this step for an update to an open PR or diff, unless the user asked for a review. If the
guard hook then blocks the submit command, it couldn't tell the update from a new PR (`sl pr submit`
leaves no `Differential Revision:` line in the commit message): run
`bash ~/dotfiles/claude/mark-reviewed.sh` and submit again.

Spawn the `code-reviewer` agent with the committed change as its scope: `BASE...HEAD` for git (e.g.
`origin/main...HEAD`, reviewed with `git diff`), or `.` for Sapling (`sl show .`). Don't point it at
the working tree: the review would cover the unrelated edits step 2 left out, and fixing them would
pull them into the PR.

Then act on its confirmed findings:

- Fix every confirmed Critical and Warning finding.
- Apply Suggestions that are clearly right and cheap; skip ones that are matters of taste.
- Stop and ask when a finding needs a product or design decision the user hasn't made.
- Run the tests the fixes affect, then fold the fixes into the change (amend for Sapling, commit
  or amend per the repository's convention for git).

Review once. Re-run the review only if the fixes changed the design rather than details: a second
pass over detail fixes mostly re-raises taste-level Suggestions and costs another full review.

Then, with the same scope, invoke the `test-janitor` skill and fold its edits into the change, then
the `comment-janitor` skill and fold its edits in. That order lets each one see what the step before
it added: the janitors cover the fixes, and the comment-janitor covers the new tests. Both edit in
place and neither changes production behavior (the test-janitor may at most inject a clock a test
needs), so they need no review of their own.

If the test-janitor finds a bug (a restored or added test that fails), fix it the way a Critical
review finding is fixed, with its tests passing and the fix folded in, before the comment-janitor
runs.

After the last commit or amend, record the review: run `bash ~/dotfiles/claude/mark-reviewed.sh`
in the repository. The guard hook blocks opening a PR or submitting a new diff for a commit that
isn't marked, and amending gives the commit a new hash, so mark it again after any later change
made before it is opened.

## 4. Open it

Write the title and body from the final change, not the conversation: what changed and why, and a
test plan listing what was actually run. Use the repository's PR template
(`.github/pull_request_template.md` or similar) when it has one, and end the body with any
attribution lines the session requires.

- GitHub: push the branch, then `gh pr create`. Open it as a draft only if the user asked for one
  (`draft` in the argument, or in their words). For an update, push and bring the body up to date
  with `gh pr edit --body-file` instead of opening another PR, keeping any edits a person made to
  its body.
- Phabricator: submit with the repository's documented command, publishing for review unless the
  user asked for a draft. Updating an existing diff resubmits the amended commit.

If the push or submit fails on permissions or the sandbox, give the user the exact command to run
with `!` rather than retrying.

## 5. Report

The PR or diff URL, the review findings that were fixed, any that were skipped with a one-line
reason each, and what the test-janitor and comment-janitor changed or flagged. For an update that
went up without a review, say that it did.
