#!/usr/bin/env bash

# Claude Code PreToolUse hook, merged into ~/.claude/settings.json by the setup
# scripts. Denies commands that destroy work or history (recursive force
# deletes, force pushes, hard resets), commands that skip the repo's git hooks
# (--no-verify, git commit -n), and edits to .env files or anything inside
# .git/. `git push --force-with-lease` stays allowed.
#
# Once the pr skill is linked into ~/.claude/skills, it also denies opening a
# PR (gh pr create, gh pr ready) or submitting a diff until /clean-code has
# passed on the current commit, which the pr skill records with
# claude/mark-reviewed.sh. Diff submit commands differ by machine, so they come
# from ~/.config/claude/pr-commands: one extended regex per line for the
# command and its subcommand (no ^ or $), with blank and # lines skipped. The
# gate is a reminder, not a lock: it checks the session's directory and its
# commit when the command starts, and doesn't look inside bash -c "...".
#
# Test: bash claude/guard.test.sh

set -uo pipefail

# shellcheck source=lib/reviewed.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/reviewed.sh"

# Fail open without jq; the settings merge needs jq too, so this only happens
# if jq was removed after setup.
command -v jq &> /dev/null || exit 0

input=$(cat)

main() {
    local tool reason
    tool=$(jq -r '.tool_name // empty' <<< "$input")
    case "$tool" in
        Bash)
            local bash_command
            bash_command=$(jq -r '.tool_input.command // empty' <<< "$input")
            deny_unreviewed_pr "$bash_command" "$(jq -r '.cwd // empty' <<< "$input")"
            reason=$(command_reason "$bash_command") || exit 0
            case "$reason" in
                "git --no-verify" | "git commit -n")
                    deny "Blocked: the command matches '$reason', which skips the repo's git hooks. Fix what the hook reports and run the command without it, or ask the user for help."
                    ;;
                *)
                    deny "Blocked: the command matches '$reason'. If it's really needed, ask the user to run it themselves."
                    ;;
            esac
            ;;
        Edit | Write | MultiEdit | NotebookEdit)
            reason=$(file_reason "$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<< "$input")") &&
                deny "Blocked: editing $reason files is not allowed. Ask the user to make this change."
            ;;
    esac
    exit 0
}

# Short flags are matched as bundles (-rf, -fv, -fu), so extra letters don't
# slip past. A command name may follow a path (/bin/rm), a backslash (\rm) or a
# subshell opener, not just a separator. Labels line up with the regexes by
# index.
START='(^|[;&|[:space:]()`/\\])'
# After a flag: whitespace, the end, a shell separator or a redirection
# (--no-verify; echo, -f&& ..., (git push --force), -n>log), so a chained
# command or redirected output can't hide the flag.
END='([;&|()<>`[:space:]]|$)'
COMMAND_REGEXES=(
    "${START}"'rm[[:space:]]+-[[:alnum:]]*([rR][[:alnum:]]*[fF]|[fF][[:alnum:]]*[rR])'
    "${START}"'rm[[:space:]]+([^;&|]*[[:space:]])?(-[[:alnum:]]*[rR][[:alnum:]]*|--recursive)([[:space:]][^;&|]*)*[[:space:]](-[[:alnum:]]*[fF][[:alnum:]]*|--force)'"${END}"
    "${START}"'rm[[:space:]]+([^;&|]*[[:space:]])?(-[[:alnum:]]*[fF][[:alnum:]]*|--force)([[:space:]][^;&|]*)*[[:space:]](-[[:alnum:]]*[rR][[:alnum:]]*|--recursive)'"${END}"
    "${START}"'git[[:space:]]+([^;&|]*[[:space:]])?push([[:space:]][^;&|]*)*[[:space:]](-[[:alnum:]]*f[[:alnum:]]*|--force)'"${END}"
    "${START}"'git[[:space:]]+([^;&|]*[[:space:]])?push([[:space:]][^;&|]*)*[[:space:]]--mirror'"${END}"
    "${START}"'git[[:space:]]+([^;&|]*[[:space:]])?push([[:space:]][^;&|]*)*[[:space:]][+][^[:space:]]'
    "${START}"'git[[:space:]]+([^;&|]*[[:space:]])?reset([[:space:]][^;&|]*)*[[:space:]]--hard'"${END}"
    # Any git subcommand: commit, push, merge, rebase and am all take it. Git
    # accepts any unambiguous prefix of a long option (--no-verif, --no-veri;
    # shorter ones clash with --no-verbose on commit and push, not on am), so
    # every prefix down to --no-v counts.
    "${START}"'git[[:space:]]+([^;&|]*[[:space:]])?--no-v(e(r(i(fy?)?)?)?)?'"${END}"
    # -n is --no-verify only for commit (push -n is a dry run). A bundle is
    # commit's value-free short options (a e i o p q s v z, from git commit -h),
    # then optionally one that takes a value (F m c C t S U u),
    # given next (-anm "msg") or attached (-nmmsg, -nuall). An n after a
    # value-taking option is part of the value, so -mnope and -uno pass.
    "${START}"'git[[:space:]]+([^;&|]*[[:space:]])?commit([[:space:]][^;&|]*)*[[:space:]]-[aeiopqsvz]*n[aeiopqsvz]*([mFCctSUu][^[:space:]]*)?'"${END}"
)
COMMAND_LABELS=(
    "rm -rf"
    "rm -r ... -f"
    "rm -f ... -r"
    "git push --force"
    "git push --mirror"
    "git push +refspec"
    "git reset --hard"
    "git --no-verify"
    "git commit -n"
)

# Quoted text with spaces or shell symbols in it is checked as a command of
# its own and replaced by a placeholder in the outer command, so
# `git commit -m 'fix push -f'` passes while `bash -c "rm -rf x"` is still
# caught. Quoted text that is a single word is the same word to the shell, so
# its quotes are dropped instead: "--no-verify", '-n' and "+main" stay flags.
# A single word that is an option's value (after = or VALUE_OPTION) stays a
# placeholder, so `git commit -m "--no-verify"` and `git log --grep "-n"` pass.
# Newlines separate commands, so a flag on the next line can't complete a match.
#
# Git options whose value is the next word. -S is left out because its key
# must be attached, and -e because it takes no value on commit (git grep -e
# does, so `git grep -e "--no-verify"` is blocked; rare and harmless).
VALUE_OPTION='(=|(^|[[:space:]])(-m|--message|-F|--file|-C|-c|--reuse-message|--reedit-message|-t|--template|--author|--date|--grep|--format|--pretty|-G)[[:space:]]+)$'

command_reason() {
    local rest="${1//$'\n'/;}" quoted inner before segment
    local segments=()
    while [[ "$rest" =~ (\"[^\"]*\"|\'[^\']*\') ]]; do
        quoted="${BASH_REMATCH[1]}"
        inner="${quoted:1:${#quoted}-2}"
        before="${rest%%"$quoted"*}"
        if [[ "$inner" =~ ^[^[:space:]\;\&\|\(\)\<\>\`\"\']+$ ]] && ! [[ "$before" =~ $VALUE_OPTION ]]; then
            rest="${rest/"$quoted"/$inner}"
        else
            segments+=("$inner")
            rest="${rest/"$quoted"/Q}"
        fi
    done
    segments+=("$rest")
    for segment in "${segments[@]}"; do
        segment_reason "$segment" && return 0
    done
    return 1
}

segment_reason() {
    local index
    for index in "${!COMMAND_REGEXES[@]}"; do
        if [[ "$1" =~ ${COMMAND_REGEXES[$index]} ]]; then
            echo "${COMMAND_LABELS[$index]}"
            return 0
        fi
    done
    return 1
}

file_reason() {
    case "$1" in
        *.env.example | *.env.sample | *.env.template) return 1 ;;
        .env | .env.* | */.env | */.env.*) echo ".env" ;;
        .git/* | */.git/*) echo ".git/" ;;
        *) return 1 ;;
    esac
}

PR_COMMAND_REGEX='gh[[:space:]]+pr[[:space:]]+(create|ready)'
PR_COMMANDS_FILE="${HOME}/.config/claude/pr-commands"
# Where a command name can start: the beginning, a separator or a subshell
# opener, then optional VAR=value assignments and a path. Mentions inside an
# argument, such as a commit message, don't count.
COMMAND_START=$'(^|[;&|(\n])[[:space:]]*([[:alpha:]_][[:alnum:]_]*=[^[:space:]]*[[:space:]]+)*([^[:space:];&|]*/)?'

deny_unreviewed_pr() {
    [[ -e "${HOME}/.claude/skills/pr" ]] || return 0
    is_pr_command "$1" || return 0
    local commit
    # Outside a git or Sapling checkout there's no commit to check, and the
    # command itself will fail, so fail open.
    commit=$(current_commit "${2:-$PWD}") || return 0
    [[ -e "${REVIEWED_DIR}/${commit}" ]] && return 0
    deny "Blocked: open or update PRs and diffs with /pr, which runs /clean-code and fixes what it finds first. If /pr isn't a skill in this session, read ~/dotfiles/claude/skills/pr/SKILL.md and follow it."
}

# Matches the built-in regex and each pr-commands line on their own, so a line
# that doesn't compile is reported and skipped instead of turning the whole
# gate off. Quoted text is dropped first, so a quoted mention doesn't count.
is_pr_command() {
    local unquoted pattern regex status
    unquoted=$(sed -E "s/\"[^\"]*\"/Q/g; s/'[^']*'/Q/g" <<< "$1")
    local patterns=("$PR_COMMAND_REGEX")
    if [[ -r "$PR_COMMANDS_FILE" ]]; then
        while IFS= read -r pattern || [[ -n "$pattern" ]]; do
            pattern="${pattern%$'\r'}"
            [[ -z "${pattern//[[:space:]]/}" || "$pattern" == \#* ]] && continue
            patterns+=("$pattern")
        done < "$PR_COMMANDS_FILE"
    fi
    for pattern in "${patterns[@]}"; do
        regex="${COMMAND_START}(${pattern})${END}"
        [[ "$unquoted" =~ $regex ]]
        status=$?
        [[ $status -eq 0 ]] && ! [[ "$unquoted" =~ (--help|ready[[:space:]]+--undo) ]] && return 0
        [[ $status -eq 2 ]] && echo "guard.sh: skipped an invalid pattern in ${PR_COMMANDS_FILE}: ${pattern}" >&2
    done
    return 1
}

deny() {
    jq -n --arg reason "$1" '{
        hookSpecificOutput: {
            hookEventName: "PreToolUse",
            permissionDecision: "deny",
            permissionDecisionReason: $reason
        }
    }'
    exit 0
}

main
