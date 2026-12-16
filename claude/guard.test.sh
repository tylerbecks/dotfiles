#!/usr/bin/env bash

# Tests for claude/guard.sh. Run: bash claude/guard.test.sh

set -uo pipefail

GUARD="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/guard.sh"
failures=0

check() {
    local expected="$1" tool="$2" field="$3" value="$4" output actual
    output=$(jq -n --arg tool "$tool" --arg field "$field" --arg value "$value" \
        '{tool_name: $tool, tool_input: {($field): $value}}' | bash "$GUARD")
    if [[ "$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<< "$output" 2> /dev/null)" == "deny" ]]; then
        actual=deny
    else
        actual=allow
    fi
    if [[ "$actual" != "$expected" ]]; then
        echo "FAIL: expected $expected, got $actual: $tool $value"
        failures=$((failures + 1))
    fi
}

deny_command() { check deny Bash command "$1"; }
allow_command() { check allow Bash command "$1"; }
deny_file() { check deny Edit file_path "$1"; }
allow_file() { check allow Edit file_path "$1"; }

deny_command 'rm -rf build'
deny_command 'rm -fr build'
deny_command 'rm -Rfv build'
deny_command 'rm -r build -f'
deny_command 'rm --force --recursive build'
deny_command 'cd /tmp && rm -rf x'
deny_command '/bin/rm -rf build'
deny_command '\rm -rf build'
# shellcheck disable=SC2016 # the guard must see the unexpanded $(...)
deny_command 'echo $(rm -rf build)'
deny_command '(cd /tmp; rm -rf x)'
deny_command 'bash -c "cd /tmp && rm -rf x"'
deny_command 'git push --force'
deny_command 'git push -f origin main'
deny_command 'git push -uf origin feature'
deny_command 'git -C repo push origin --force'
deny_command 'git push --mirror'
deny_command 'git push origin +main'
deny_command 'git commit -m "wip" && git push -f'
deny_command 'git reset --hard origin/main'
deny_command 'git reset --hard'
deny_command 'git commit --no-verify -m "wip"'
deny_command 'git push --no-verify origin feature'
deny_command 'git -C repo merge --no-verify feature'
deny_command 'git commit -n -m "wip"'
deny_command 'git commit -anm "wip"'
deny_command 'git add . && git commit -qn'
deny_command 'git commit --allow-empty -nmattached'
deny_command 'git commit -nm"wip"'
deny_command 'git commit -nuall -m "wip"'
deny_command 'git commit -on --amend --allow-empty -m "wip"'
deny_command 'git commit -in -m "wip" file.txt'
deny_command 'git commit --allow-empty -m wip --no-verify; echo done'
deny_command 'git commit -n&& git push'
deny_command 'git push -f; echo done'
deny_command '(git push --force)'
deny_command 'git reset --hard&&ls'
deny_command 'git commit --allow-empty -m wip --no-verify>commit.log'
deny_command 'git commit -m wip -n>commit.log'
deny_command 'git commit --allow-empty -m wip "--no-verify"'
deny_command "git commit -m wip '-n'"
deny_command 'git commit -m wip --no-"verify"'
deny_command 'git push origin "+main"'
deny_command 'git commit -a "--no-verify" -m wip'
deny_command 'git commit -S "--no-verify" -m wip'
deny_command 'git commit --allow-empty -m wip -e "--no-verify"'
deny_command 'git commit --allow-empty -m wip --no-verif'
deny_command 'git push --no-veri origin feature'
deny_command 'git am --no-v patch.mbox'

allow_command 'rm build/output.txt'
allow_command 'rm -r build'
allow_command 'rm -f build/output.txt'
allow_command 'git push -u origin feature'
allow_command 'git push --force-with-lease=feature:abc123 origin feature'
allow_command 'git reset --soft HEAD~1'
allow_command 'git reset HEAD file.txt'
allow_command 'echo "use rm carefully"'
allow_command "git commit -m 'fix push -f bug'"
allow_command $'rm -r build\nls -f'
allow_command $'git push origin main\nls -f'
allow_command 'git push -n origin main'
allow_command 'git commit -uno -m "wip"'
allow_command 'git commit -mnope'
allow_command 'git commit -m "wip" && git push origin "feature"'
allow_command 'git commit -m "skip with -n or --no-verify" > commit.log'
allow_command 'git commit --allow-empty -m "--no-verify"'
allow_command 'git commit --message="-n"'
allow_command 'git log --grep "--no-verify"'
allow_command 'git commit --no-verbose -m "wip"'
allow_command 'git log -n 5'
allow_command "git commit -m 'explain why --no-verify is blocked'"

deny_file '.env'
deny_file '/repo/.env'
deny_file '/repo/apps/api/.env.local'
deny_file '/repo/.git/config'
check deny NotebookEdit notebook_path '/repo/.git/hooks/pre-commit'
check deny Write file_path '/repo/.env.production'

allow_file '/repo/.env.example'
allow_file '/repo/apps/api/.env.template'
allow_file '/repo/.envrc'
allow_file '/repo/.github/workflows/ci.yml'
allow_file '/repo/.gitignore'
allow_file '/repo/src/env.ts'

check allow Read file_path '/repo/.env'

# The PR gate: a temporary HOME and repo, so the real ~/.claude and
# ~/.cache aren't touched.
gate_home=$(mktemp -d)
gate_repo="${gate_home}/repo"
git init -q "$gate_repo"
git -C "$gate_repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init

pr_check() {
    local expected="$1" command="$2" label="$3" output actual
    output=$(jq -n --arg command "$command" --arg cwd "$gate_repo" \
        '{tool_name: "Bash", tool_input: {command: $command}, cwd: $cwd}' | HOME="$gate_home" bash "$GUARD" 2> /dev/null)
    if [[ "$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<< "$output" 2> /dev/null)" == "deny" ]]; then
        actual=deny
    else
        actual=allow
    fi
    if [[ "$actual" != "$expected" ]]; then
        echo "FAIL: expected $expected, got $actual: PR gate, $label: $command"
        failures=$((failures + 1))
    fi
}

# Each step changes the gate's state for the steps after it.
pr_check allow 'gh pr create --fill' 'off until the pr skill is linked'
mkdir -p "${gate_home}/.claude/skills/pr"
pr_check deny 'gh pr create --fill' 'unmarked commit'
pr_check deny 'git push origin HEAD && gh pr create --fill' 'later in a chain'
pr_check allow 'git push origin HEAD && gh pr ready 12' 'pushing to an open PR and marking it ready'
pr_check allow 'git commit -m "deny gh pr create until reviewed"' 'mentioned in a message'
pr_check allow 'echo next, gh pr create' 'an argument, not a command'
pr_check allow 'gh pr create --help' 'help'
pr_check deny 'gh pr create --help && gh pr create --fill' 'help exempts only its own command'
pr_check allow $'git commit -m "Document the command:\ngh pr create --fill\nfor later"' 'mentioned in a multi-line message'
pr_check allow $'cat <<\'EOF\' > notes.md\ngh pr create --fill\nEOF' 'inside a heredoc body'
pr_check deny $'cat <<EOF > notes.md\nhi\nEOF\ngh pr create --fill' 'after a heredoc ends'
pr_check deny 'tr a b <<< x && gh pr create --fill' 'after a here-string'
pr_check allow 'diffs submit' 'not configured'
mkdir -p "${gate_home}/.config/claude"
printf 'foo(bar\n\n# a comment\ndiffs[[:space:]]+submit' > "${gate_home}/.config/claude/pr-commands"
pr_check deny 'diffs submit' 'configured, last line without a newline'
pr_check deny 'gh pr create --fill' 'built-in still gated next to an invalid pattern'
pr_check allow 'git status && gh pr view 12' 'blank line adds no pattern'
(cd "$gate_repo" && HOME="$gate_home" bash "$(dirname "$GUARD")/mark-reviewed.sh" > /dev/null)
pr_check allow 'gh pr create --fill' 'marked commit'
git -C "$gate_repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m next
pr_check deny 'gh pr create --fill' 'new commit after the mark'
# The review gates opening a diff, not updating one.
git -C "$gate_repo" -c user.name=t -c user.email=t@t commit -q --allow-empty \
    -m 'Amended after review' -m 'Differential Revision: https://phabricator.example.com/D123'
pr_check allow 'diffs submit' 'update to a commit that already has a diff'
pr_check deny 'diffs submit && gh pr create --fill' 'a new PR from a commit that already has a diff'
git -C "$gate_repo" -c user.name=t -c user.email=t@t commit -q --allow-empty \
    -m 'Explain the Differential Revision: line'
pr_check deny 'diffs submit' 'new diff stacked on an open one, only mentioning the line'
rm -r "$gate_home"

if [[ $failures -gt 0 ]]; then
    echo "$failures failed"
    exit 1
fi
echo "all guard tests passed"
