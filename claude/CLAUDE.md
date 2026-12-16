## Available CLI Tools

When suggesting command-line solutions, use these modern tools:

- **rg**: Use instead of grep (faster, respects .gitignore)
  Example: `rg "pattern" ./src`

- **fd**: Use instead of find (better syntax, colored output)
  Example: `fd "\.js$" ./project`

- **ack**: Code-optimized search
  Example: `ack --python "function"`

- **jq**: JSON processor
  Example: `cat data.json | jq '.items[]'`

- **gsed**: GNU sed for text processing
  Example: `gsed -i 's/old/new/g' file.txt`

- **fzf**: Fuzzy finder for interactive selection
  Example: `history | fzf`

Prefer these tools over older alternatives when applicable.

## CodeGraph

In repositories indexed by CodeGraph (a `.codegraph/` directory exists at the repo root), reach for it BEFORE grep/find or reading files when you need to understand or locate code:

- **MCP tool** (when available): `codegraph_explore` answers most code questions in one call — the relevant symbols' verbatim source plus the call paths between them, including dynamic-dispatch hops grep can't follow. Name a file or symbol in the query to read its current line-numbered source. If it's listed but deferred, load it by name via tool search.
- **Shell** (always works): `codegraph explore "<symbol names or question>"` prints the same output.

If there is no `.codegraph/` directory, skip CodeGraph entirely — indexing is the user's decision.

## Tests

Repository testing guides (`TESTING.md`, `AGENTS.md`, `CONTRIBUTING.md`) take precedence over these defaults. Load the `writing-tests` skill before writing or changing a test.

- Test behavior, not declarations. A test earns its place by failing when caller-visible behavior breaks and staying green through a refactor. Re-asserting a constant, declaration, or mock's own setup tests nothing.
- While working, run only the tests your change affects. Run full suites only when asked or when shared test infrastructure changed, and then through the `test-runner` agent.
- Never make a run pass by weakening, skipping, or deleting an existing assertion, adding a retry, raising a timeout, or adding a sleep (replacing a short fixed wait with a condition wait is fine). If an existing test is wrong, fix it and say why.
- No sleeps or short fixed waits in tests: wait on a condition or advance an injected clock.
- If a failure looks unrelated to your change, rerun that test once before touching code. Stop after three failed fix attempts on one test and report what you found.

## Pull requests and diffs

Open a new PR or diff only through the `pr` skill (`/pr`), which runs `/clean-code` and fixes its findings first. Subagents that open PRs or diffs follow the same rule. Where the `pr` skill is linked into `~/.claude/skills`, the guard hook blocks opening a PR or submitting a new diff for a commit that hasn't been through it.

`/clean-code` runs once, when the PR or diff is opened. An update to an open one never gets it again unless I ask for a review: it is too slow to run on every push. Push follow-up commits or resubmit the diff directly, or through `/pr` when I ask for the PR or diff to be updated, since it also brings the description up to date and skips the review.

Some hosted sessions link `~/.claude/agents` but not `~/.claude/skills`. There, when a dotfiles skill such as `pr`, `clean-code` or `writing-tests` isn't listed, read `~/dotfiles/claude/skills/<name>/SKILL.md` and follow it.
