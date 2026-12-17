#!/usr/bin/env bash

# Records that the /pr review passed on the current commit, which guard.sh
# requires before opening a PR or submitting a new diff. The pr skill runs it
# after its last commit or amend. Works in git and Sapling checkouts.
#
# Usage: bash ~/dotfiles/claude/mark-reviewed.sh [dir]

set -euo pipefail

# shellcheck source=lib/reviewed.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/reviewed.sh"

dir="${1:-$PWD}"
if ! commit=$(current_commit "$dir"); then
    echo "No commit to mark in ${dir}: commit the change first." >&2
    exit 1
fi
mkdir -p "$REVIEWED_DIR"
touch "${REVIEWED_DIR}/${commit}"
echo "Marked ${commit} as reviewed"
