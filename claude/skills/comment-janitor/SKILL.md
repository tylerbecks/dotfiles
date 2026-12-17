---
name: comment-janitor
description:
  Go through every comment in a change set or in named files and edit them in place — delete noise,
  fix stale ones, add the missing why. Use after finishing a piece of work, before a PR, or when
  asked to clean up comments.
argument-hint: '[file paths | git ref | blank for the current change]'
---

# Comment Janitor

Make every comment in scope earn its place: remove noise, fix what is wrong, add the why that is
missing. Edit the files. This is a cleanup, not a review report.

A comment compensates for what the code itself fails to say; the best comment is the one the code
made unnecessary. Truth lives in the code, so when a comment contradicts the code, the comment is
the bug.

If the repository has its own comment-janitor skill (`.claude/skills/comment-janitor/` or
`.agents/skills/comment-janitor/`), follow that one instead. Where the repository's docs
(`AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`) set comment conventions, they win over this file.

Argument: **$ARGUMENTS**

## Context

- Base: !`git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main`
- Working tree: !`{ git status --porcelain 2>/dev/null || sl status 2>/dev/null; } | head -30`

## Scope

`BASE` is the base above. If the GitHub remote is not named `origin`, use that remote's default
branch instead. In a Sapling repo, ignore the git Context above and use the Sapling rows.

| Argument                       | Files and lines                                                                                                                                              |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| paths                          | those files, whole                                                                                                                                           |
| empty (git)                    | `git diff $(git merge-base BASE HEAD)` plus untracked source (`git ls-files --others --exclude-standard`). On the base branch: `git diff HEAD` + untracked. |
| `A..B` / `A...B` / a rev (git) | that range, or `git show <rev>`                                                                                                                              |
| empty (Sapling)                | `sl diff -r 'max(::. & public())'` (the draft stack plus uncommitted edits) plus `sl status --unknown`                                                       |
| a rev (Sapling: `.`, hash)     | `sl show <rev>`                                                                                                                                              |
| PR number or URL               | `gh pr diff "$ARGUMENTS"`                                                                                                                                    |

Which comments are in scope:

- **Paths:** every comment in those files.
- **A change set:** every comment on a line the change added or modified, and every existing
  comment attached to code the change modified, since the change may have made it untrue. New files
  are in scope whole. Leave the rest of each file alone: unrelated comment edits bloat the diff.

Skip lockfiles, generated and vendored files, binaries, and prose docs such as Markdown.

If the files can't be edited here (a PR that isn't checked out), give the same verdicts as a list,
one `file:line` per comment, instead of editing.

## Process

1. List the files in scope, then work through them one at a time. Finish a file before starting the
   next.
2. In each file, find every comment in scope, including docblocks and trailing comments, and give
   each one a verdict: remove, fix, or keep. Every comment gets a verdict. Don't sample, don't
   stop after the obvious ones, and don't cover the rest with "and similar".
3. Read the code in scope for places that need a comment and have none.
4. Apply the edits.

When the scope is too big to read carefully in one pass (more than about 20 files), split the files
among subagents. Have each read this file and apply it to its share, and tell each why the change
was made: they don't have this conversation, and the why is what the added comments need.

## Remove

- Restates what the code does (`i += 1; // increment i`, `// Set the user name` above
  `setUserName()`)
- Narrates visible control flow (`// Loop through users` before a `for`)
- Labels a declaration by repeating its name or type (`// The counter` above `const counter`)
- Closing-brace labels (`} // end for`) and section dividers (`// --------`)
- Commented-out code with no explanation of why it is retained
- Journal / changelog entries or attribution bylines (`// Added by …`). Tickets stay.
- Docblocks that only echo the signature, exist to satisfy "every function needs a docblock", or sit
  on trivial non-public functions
- Comments you cannot decode without another module, or that describe distant behavior the local
  code does not control. Listing today's callers in reusable-API JSDoc goes stale — describe the
  _kind_ of caller, not which ones happen to use it
- Narrates the change instead of the code (`// Now uses the cache`, `// Fix: handle null`,
  `// Changed to async per review`, notes to the reviewer). That history belongs in the commit
  message. If a lasting reason is buried in it, keep the reason, restated about the code as it is:
  `// Now skips deleted users, the export API was rejecting them` becomes
  `// The export API rejects deleted users`

If a comment only exists because a name or expression is unclear, the fix is a rename or extract,
not a tidier comment. You may not change code here, so leave the comment and flag it in the report.

## Fix

A comment that contradicts the code is the bug: correct it when the intent is recoverable from the
code, otherwise delete it. The exception is a comment that predates the change, where the change
may have broken documented intent. Don't quietly rewrite that one. Update it only when the change
clearly meant the new behavior; otherwise leave it and flag it in the report, saying which side
looks wrong.

## Add

Use what you know from the codebase and this conversation. Add a 1–2 line comment when the code in
scope has, with no explanation:

- Non-obvious business logic or a load-bearing line that looks deletable
- Workarounds, edge cases, or deliberately omitted patterns ("we skip X because Y")
- Algorithm / data-structure choices that are not self-evident
- Implicit contracts between components

Only add a comment you can verify against the code. Do not add comments that restate code.

## Never remove

Why / trade-offs / design decisions; workaround and platform-quirk explanations; URLs, RFCs, ticket
numbers; opaque data-shape notes; TODOs with context; public-API docs that add information; license
headers.

Also anything a tool reads: shebangs, lint and type-checker directives (`eslint-disable`,
`# shellcheck disable=`, `# type: ignore`, `@ts-expect-error`), build tags, pragmas, editor
modelines, and the reason written next to a directive.

## Rules

- Change comments only, never code.
- Match the file's comment style.
- Every comment gets looked at, but when in doubt about the verdict, leave the comment alone.

## Verify

Read the resulting diff: every changed line is a comment, or the blank line a deleted one left
behind. If the repository has a formatter, run it on the files you touched. Tests are only needed
if a code line changed, which means something went wrong: revert that edit.

## Report

One block per file, then anything flagged:

```
### path/to/file.ts
Removed: N (restated code, narrated the change)
Fixed: J (stale)
Added: M (explained the retry cap)
Kept: K
```

- **Flagged for the author:** unclear names or expressions a comment was propping up, with the
  rename or extract to make.
- **Possible broken intent:** comments that predate the change and now contradict the code, with
  which side looks wrong.
