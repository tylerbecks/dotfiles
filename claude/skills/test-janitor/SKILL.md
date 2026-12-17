---
name: test-janitor
description:
  Go through the tests of a change set and edit them in place — delete tests that should not exist,
  fix weak or flaky ones, add the missing ones. Use after finishing a piece of work, before a PR, or
  when asked to clean up a change's tests.
argument-hint: '[file paths | git ref | blank for the current change]'
---

# Test Janitor

Leave the change tested at the right density: remove the tests that should not exist, fix the weak
ones, add the ones that are missing. Edit the test files. This is a cleanup, not a review report.

The question is whether the change is tested at the right density, not whether more tests exist.
Agent-written changes fail more often from too many tests than from too few.

If the repository has its own test-janitor skill (`.claude/skills/test-janitor/` or
`.agents/skills/test-janitor/`), follow that one instead. If it has a testing guide (`TESTING.md`,
or a testing section in `AGENTS.md` / `CONTRIBUTING.md`), that guide is the standard; where it
disagrees with this file, follow it. Every test you add or rewrite follows the `writing-tests`
skill, so load it before the first edit.

To trim an existing test directory regardless of what changed, use `test-audit` instead.

Argument: **$ARGUMENTS**

## Context

- Base: !`git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main`
- Working tree: !`{ git status --porcelain 2>/dev/null || sl status 2>/dev/null; } | head -30`

## Scope

`BASE` is the base above. If the GitHub remote is not named `origin`, use that remote's default
branch instead. In a Sapling repo, ignore the git Context above and use the Sapling rows.

| Argument                       | Change                                                                                                                                                       |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| empty (git)                    | `git diff $(git merge-base BASE HEAD)` plus untracked source (`git ls-files --others --exclude-standard`). On the base branch: `git diff HEAD` + untracked. |
| `A..B` / `A...B` / a rev (git) | that range, or `git show <rev>`                                                                                                                              |
| empty (Sapling)                | `sl diff -r 'max(::. & public())'` (the draft stack plus uncommitted edits) plus `sl status --unknown`                                                       |
| a rev (Sapling: `.`, hash)     | `sl show <rev>`                                                                                                                                              |
| PR number or URL               | `gh pr diff "$ARGUMENTS"`                                                                                                                                    |
| paths                          | those test files, whole, or the tests of those source files                                                                                                  |

Which tests are in scope for a change set:

- every test the change added or modified;
- the existing tests of production code the change modified or removed, since the change may have
  left them stale or pointless;
- every behavior the change adds or alters, whether or not it has a test yet.

Leave unrelated tests in the same files alone. If the change is docs or config with nothing to
test, say so and stop.

With paths there is no change to compare against: step 1 lists the behaviors of the source under
test instead, and Restore doesn't apply.

If the files can't be edited here (a PR that isn't checked out), give the same verdicts as a list,
one `file:line` per test, instead of editing.

## Process

1. Read the production change. Write down each behavior it adds, alters, or removes in one sentence.
2. List every test in scope and give each one (a test, a parameterized case, or a single assertion)
   a verdict: restore, remove, rewrite, or keep. Every test gets a verdict. Don't sample, don't
   stop after the obvious ones, and don't cover the rest with "and similar".
3. For each behavior from step 1, decide whether it needs a test it doesn't have.
4. Make the edits, then verify them.

When the scope is too big to read carefully in one pass (more than about 20 files), split the files
among subagents. Have each read this file and `writing-tests` and apply them to its share, and tell
each what the change is meant to do: they don't have this conversation, and expected values come
from the requirement.

Name layers the way the repository does. The usual three are unit (pure logic, one module, no
I/O), component or UI (where that tree already has such tests), and integration or end-to-end
(behavior through a real public interface: an API endpoint, a CLI, a service boundary). Prefer the
lowest layer that reproduces the behavior.

## Restore

Check every edit the change made to an existing test, especially when the same change touches the
code that test covers. Put back what was weakened unless the change states a reason:

- a removed, loosened, or skipped assertion (`toEqual` to `toBeDefined`, an exact value to a range,
  a deleted case, a new `skip` / `#[ignore]` / `XCTSkip` / `@Ignore` / `pytest.mark.skip`);
- an expected value changed to match new output when the change was not meant to alter that
  behavior;
- an added retry, a new sleep, or a raised timeout (replacing a short fixed wait with a condition
  wait is not one).

If the restored test then fails, the change broke that behavior. Leave the test restored and
failing, list it under Bugs found, and carry on with the rest; don't weaken it again and don't patch
production code to get past it.

## Remove

- **Tombstones:** tests for a feature, path, or export the change just removed, including
  assertions that the old thing is absent.
- **Duplicates:** new tests that re-cover what an existing test already covers at the same or a
  cheaper layer.
- **Tests of implementation details** rather than behavior.
- **Tautologies and change detectors:** tests that restate a production constant, default, route
  field, registry entry, style token, or configuration literal instead of exercising its effect,
  including checking a field against the same constant assigned to it. An exact-value assertion
  earns its place only for an outside or cross-module contract whose consumer you can name.
- **Tests of what the type system already enforces.**
- **Tests of the test's own mock wiring, or of framework behavior the app does not shape:** a
  schema rejecting a wrong type, a view rendering a static string unconditionally. Text that
  depends on state, permissions, errors, or formatting is caller-visible behavior; leave it.
- **Tests of local-only dev tooling** that writes no production data.
- **A pile where one would do:** several unit tests where one test of the actual interface gives
  more confidence, or several tests of one behavior that differ only in inputs. Merge them into
  one test or one parameterized table.

In a mixed test, remove the smallest useless unit (an assertion, a parameterized case, or the whole
test) so the behavioral coverage stays. For every removal, name what still covers the behavior, or
say why nothing needs to.

## Rewrite

- **Assertions that hide the failing value:** `expect(<predicate>).toBe(true)`, `assert!(a == b)`.
  Use `toEqual` / `toContain` / `toHaveLength` / `assert_eq!`.
- **Spying on internals** instead of asserting output, or mocking an in-process module instead of
  using the real one.
- **Sleeps and short fixed waits:** `sleep`, `Thread.sleep`, `Task.sleep`, `time.sleep`,
  `tokio::time::sleep` on a real clock, a `setTimeout` promise, an XCTest `timeout:` under five
  seconds. Wait on a condition or advance an injected clock.
- **Dependence on order,** on shared state another test leaves behind, on the real network, or on
  production data in a gating lane.
- **Integration tests that call internal functions or the database directly** instead of the public
  interface they claim to exercise. Move them to the unit layer.

A rewrite asserts at least what the original did.

## Add

Add only what affects correctness. Don't test cases that cannot happen, and don't add tests for
coverage's own sake: one test per behavior, and a change usually needs a few.

- **A bug fix with no regression test.** Add the failing-before, passing-after case at the lowest
  layer that reproduces the bug. Use the conversation and the commit message to tell whether the
  change is a fix; if neither says so, don't guess.
- **New branching with no test,** when sibling modules in the same tree already have tests.
- **A missing boundary case** when the change touches comparisons, index math, date-range filters,
  or limits.

## Keep

- Regression tests from a real bug fix (`git log -S '<test name>'` finds the fix).
- Tests that pin an outside contract: a released API field, wire enum value, analytics event,
  feature-flag key, persisted format, or cross-platform fixture.
- Tests that check caller-visible behavior through a public surface and would fail if it broke.
- Tests that guard a production-safety mechanism: test-user guards, cleanup sweeps, leases.
- Behavior tests in areas the repository's docs or the user call core or protected. Rewrite those
  only to strengthen them.

Never remove a test only because it has never failed or because it is slow.

## Rules

- Change test code only. The one exception is injecting a clock or dispatcher a rewrite needs, kept
  minimal and behavior-preserving.
- Don't build shared test support (a wait helper, a fake) when the repository has one; use it. If a
  fix needs something bigger, flag it instead of building it.
- A skipped test the change added with no ticket: unskip it if it passes, otherwise flag it.
- If a test fails before you touch it, leave it alone and report it with its error.
- Every test gets looked at, but when a verdict is a real toss-up between keep and remove, keep the
  test and note it in the report.

## Verify

Finish each added or rewritten test the way `writing-tests` says: see it fail against the old
behavior, run it ten times, and run only the tests the edits affect (the `test-runner` agent keeps
their output out of the conversation). A new test that fails against the change has found a bug:
keep the test as written, list it under Bugs found, and carry on, instead of adjusting the expected
value to match.

Then read the resulting diff: it touches test files and nothing else, apart from an injected clock.

## Report

One block per file, then anything flagged:

```
### path/to/foo.test.ts
Restored: 1 (exact-value assertion loosened to a range)
Removed: N (tombstones for the deleted export; still covered by: nothing to cover)
Rewritten: J (sleep replaced with a condition wait)
Added: M (regression test for the empty-cart crash, unit layer)
Kept: K
```

- **Bugs found:** a restored or added test that fails against the change, with its error.
- **Flagged for the author:** tests that were failing already, skips that need a ticket, gaps that
  need test support the repository doesn't have, and toss-ups that were kept.
