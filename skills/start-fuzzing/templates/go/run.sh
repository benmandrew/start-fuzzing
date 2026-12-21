#!/usr/bin/env bash
# fuzz/run.sh [SECONDS]      build the target, then fuzz for SECONDS (default 60)
# fuzz/run.sh --replay FILE  build the target, then run one input
# Engine: Go's own fuzzer (go test -fuzz). Tested with Go 1.26 and 1.27.
# The interface is in the start-fuzzing skill, step 4. Edit the lines marked EDIT.
# The target itself is a Fuzz function in a _test.go file beside the code.
#
# Settings, from the environment:
#   FUZZ_SKIP     checks to turn off, by name, comma-separated. Fuzzing defaults to
#                 skip_default below; replay defaults to none. FUZZ_SKIP= turns all on.
#   FUZZ_EMPTY=1  start from nothing (step 5). The target must skip its f.Add seeds
#                 when FUZZ_NO_SEEDS is set, which this script sets.
#   FUZZ_WORKERS  workers (default 1)
#   FUZZ_RSS_MB   soft memory limit (GOMEMLIMIT). Go has no setting for the time
#                 or the length of one input.
# Exit status: 0 nothing failed, 1 an input failed, 2 the build or the fuzzer failed.
# Go saves a failing input in the package's testdata/fuzz/; this script moves it to
# fuzz/crashes/, so that the project's ordinary tests do not start to fail.
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
mode=run
if [ "${1:-}" = --replay ]; then
    mode=replay
    [ -f "${2:-}" ] || { echo "usage: $0 --replay FILE" >&2; exit 2; }
    input=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
fi
cd "$root" || exit 2

# EDIT: the package and the Fuzz function, and one skip name for each finding
# reported but not fixed.
pkg=./parser
fn=FuzzParse
skip_default=""

: "${FUZZ_WORKERS:=1}" "${FUZZ_RSS_MB:=1024}"
if [ "$mode" = replay ]; then : "${FUZZ_SKIP=}"; else : "${FUZZ_SKIP=$skip_default}"; fi
export FUZZ_SKIP
export GOMEMLIMIT="${FUZZ_RSS_MB}MiB"
ulimit -c 0 2>/dev/null
mkdir -p fuzz/crashes fuzz/logs
[ -f fuzz/.gitignore ] || printf 'crashes/\nlogs/\n' >fuzz/.gitignore
log=fuzz/logs/$mode.log
testdata="$pkg/testdata/fuzz/$fn"

go test -count=1 -run='^$' "$pkg" >"$log" 2>&1 \
    || { tail -n 20 "$log"; echo "run.sh: build failed; log: $log"; exit 2; }

if [ "$mode" = replay ]; then
    head -n 1 "$input" | grep -q '^go test fuzz v1$' \
        || { echo "run.sh: $input is not in Go's corpus format" >&2; exit 2; }
    entry="replay-$$"
    mkdir -p "$testdata"
    cp "$input" "$testdata/$entry"
    trap 'rm -f "$testdata/$entry"; rmdir "$testdata" "$pkg/testdata/fuzz" "$pkg/testdata" 2>/dev/null' EXIT
    go test -count=1 -run="^$fn/$entry\$" "$pkg"
    exit $?
fi

secs=${1:-60}
case "$secs" in ""|*[!0-9]*) echo "usage: $0 [SECONDS] | --replay FILE" >&2; exit 2 ;; esac
stamp=$(mktemp); moved=$(mktemp)
aside=""
restore() {
    # Move new failing inputs out first, then put back what was set aside.
    if [ -d "$testdata" ]; then
        find "$testdata" -type f -newer "$stamp" | while IFS= read -r f; do
            mv "$f" "fuzz/crashes/$fn-$(basename "$f")"
            echo "fuzz/crashes/$fn-$(basename "$f")" >>"$moved"
        done
    fi
    if [ -n "$aside" ]; then
        rm -rf "$testdata"; mv "$aside/saved" "$testdata"; rm -rf "$aside"
    fi
    rmdir "$testdata" "$pkg/testdata/fuzz" "$pkg/testdata" 2>/dev/null
    [ -n "${cache:-}" ] && rm -rf "$cache"
    rm -f "$stamp"
    trap - EXIT
}
trap restore EXIT
if [ "${FUZZ_EMPTY:-0}" = 1 ]; then
    export FUZZ_NO_SEEDS=1
    cache=$(mktemp -d); export GOCACHE=$cache
    if [ -d "$testdata" ]; then aside=$(mktemp -d); mv "$testdata" "$aside/saved"; fi
fi
sleep 1
start=$(date +%s)
go test -count=1 -run='^$' -fuzz="^$fn\$" -fuzztime="${secs}s" -fuzzminimizetime=200x \
    -parallel="$FUZZ_WORKERS" "$pkg" >>"$log" 2>&1
status=$?
echo "run.sh: fuzzed for $(($(date +%s) - start)) s" | tee -a "$log"
restore
new=$(cat "$moved"); rm -f "$moved"
echo "run.sh: log: $log; FUZZ_SKIP=$FUZZ_SKIP"
if [ -n "$new" ]; then
    echo "run.sh: failing inputs:"; echo "$new"; exit 1
elif grep -q '^--- FAIL' "$log"; then
    grep -m 3 -E 'FAIL|seed corpus' "$log"; echo "run.sh: a seed failed; see the log"; exit 1
elif [ "$status" -ne 0 ]; then
    tail -n 20 "$log"; echo "run.sh: the fuzzer stopped with status $status and saved no input"; exit 2
fi
echo "run.sh: nothing failed"
