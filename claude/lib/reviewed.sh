#!/usr/bin/env bash

# Shared by guard.sh and mark-reviewed.sh: where reviewed commits are recorded
# and how the current commit is found. Commits are recorded outside the repo,
# by id, so the gate works the same in git and Sapling checkouts and never
# touches .git/.

REVIEWED_DIR="${HOME}/.cache/claude-reviewed"

# Prints the checked-out commit's id, or fails when there's none. An empty git
# repo has no HEAD, and Sapling reports a new repo as the all-zero id; neither
# is a commit to review.
current_commit() {
    local dir="$1" commit
    commit=$(git -C "$dir" rev-parse --verify --quiet HEAD 2> /dev/null) ||
        commit=$(command -v sl &> /dev/null && cd "$dir" 2> /dev/null && sl whereami 2> /dev/null) ||
        return 1
    [[ "$commit" =~ ^[0-9a-f]{40}$ && "$commit" != 0000000000000000000000000000000000000000 ]] || return 1
    echo "$commit"
}
