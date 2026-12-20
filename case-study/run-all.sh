#!/usr/bin/env bash
# Usage: run-all.sh WORKDIR
# Runs the skill on every project in projects.txt, three at a time, and records
# the skill's hash and the seconds that each session took. Fails if any session
# failed. This starts one Claude Code session for each project. The first seven
# cost about $8 in total at API prices in December 2026.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"
work=$(cd "$1" && pwd)
(cd "${SKILL:-$here/skill}/skills" && find . -type f | sort | xargs cat | shasum -a 256) \
    >"$work/skill.sha256"

one() {
    local start=$SECONDS status=0
    "$1/run.sh" "$3" "$2" || status=$?
    printf '%s\texit %d\t%d s\n' "$3" "$status" "$((SECONDS - start))" \
        >>"$2/times.tsv"
    return "$status"
}
export -f one

cut -d ' ' -f 1 "$here/projects.txt" |
    xargs -P 3 -I{} bash -c 'one "$@"' _ "$here" "$work" {}
