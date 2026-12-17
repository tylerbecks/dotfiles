---
name: clean-code
description:
  Review the current change set for correctness, structure, and naming, and clean up its tests and
  comments in place. Use when asked to review or clean up a branch, PR, or files.
argument-hint: '[git ref | file paths | PR number]'
---

# Clean Code

If the repository has its own clean-code skill (`.claude/skills/clean-code/` or
`.agents/skills/clean-code/`), follow that one instead.

1. Spawn `code-reviewer` with the argument and scope below.
2. While it runs, invoke the `test-janitor` skill and then the `comment-janitor` skill, each with
   the same argument. They edit tests and comments in place.
3. Report the reviewer's findings, then what each janitor changed or flagged.

The reviewer's findings are reported, not fixed: the user decides what to do with them.

Argument: **$ARGUMENTS**

## Context

- Branch: !`git branch --show-current 2>/dev/null || sl log -r . -T '{node|short} {desc|firstline}' 2>/dev/null || true`
- Base: !`git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main`
- Diff stat vs base: !`git diff --stat "$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)"...HEAD 2>/dev/null | tail -8`
- Working tree: !`{ git status --porcelain 2>/dev/null || sl status 2>/dev/null; } | head -30`

## Scope

`BASE` is the base above. If the GitHub remote is not named `origin`, use that remote's default
branch instead. In a Sapling repo, ignore the git Context above and use the Sapling rows.

| Argument                       | Review                                                                                                                                                       |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| empty (git)                    | `git diff $(git merge-base BASE HEAD)` plus untracked source (`git ls-files --others --exclude-standard`). On the base branch: `git diff HEAD` + untracked. |
| PR number or URL               | `gh pr diff "$ARGUMENTS"`                                                                                                                                    |
| `A..B` / `A...B` / a rev (git) | that range, or `git show <rev>`                                                                                                                              |
| paths                          | those files, whole                                                                                                                                           |
| empty (Sapling)                | `sl diff -r 'max(::. & public())'` (the draft stack plus uncommitted edits) plus `sl status --unknown`                                                       |
| a rev (Sapling: `.`, hash)     | `sl show <rev>`                                                                                                                                              |

Drop lockfiles, generated files, generated migrations, binaries, and `.env*`.

## Report

Group the reviewer's findings by severity. Report confirmed findings only — zero is fine.
Deduplicate the same root cause; keep file and lines. Do not demand refactors of untouched legacy.
Follow them with each janitor's own report.
