#!/usr/bin/env bash
# fuzz/run.sh [SECONDS]      build the target, then fuzz for SECONDS (default 60)
# fuzz/run.sh --replay FILE  build the target, then run one input
# Engine: cargo-fuzz, for Rust. Tested with cargo-fuzz 0.13.2 and nightly-2026-10-10.
# The interface is in the start-fuzzing skill, step 4. Edit the lines marked EDIT.
# Lives in the fuzz/ folder that `cargo fuzz init` makes, beside its Cargo.toml.
#
# Settings, from the environment:
#   FUZZ_SKIP     checks to turn off, by name, comma-separated. Fuzzing defaults to
#                 skip_default below; replay defaults to none. FUZZ_SKIP= turns all on.
#   FUZZ_EMPTY=1  start from nothing: no seeds and no saved corpus (step 5)
#   FUZZ_WORKERS  workers (default 1)
#   FUZZ_RSS_MB, FUZZ_TIMEOUT, FUZZ_MAX_LEN   limits for each worker
#   FUZZ_TOOLCHAIN  default +nightly; set it empty to use the project's own
# Exit status: 0 nothing failed, 1 an input failed, 2 the build or the fuzzer failed.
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

# EDIT: the target's name in fuzz/fuzz_targets/, and one skip name for each
# finding reported but not fixed.
name=parse
skip_default=""
# EDIT: add --sanitizer none if neither the crate nor its dependencies use unsafe.
cargo_flags=""

toolchain=${FUZZ_TOOLCHAIN-+nightly}
cargo_fuzz() { cargo ${toolchain:+"$toolchain"} fuzz "$@"; }

: "${FUZZ_WORKERS:=1}" "${FUZZ_RSS_MB:=1024}" "${FUZZ_TIMEOUT:=5}" "${FUZZ_MAX_LEN:=256}"
if [ "$mode" = replay ]; then : "${FUZZ_SKIP=}"; else : "${FUZZ_SKIP=$skip_default}"; fi
export FUZZ_SKIP
ulimit -c 0 2>/dev/null
mkdir -p fuzz/crashes fuzz/logs "fuzz/corpus/$name" "fuzz/seeds/$name"
[ -f fuzz/.gitignore ] || printf 'target/\ncorpus/\nartifacts/\ncoverage/\ncrashes/\nlogs/\n' >fuzz/.gitignore
grep -q '^crashes/' fuzz/.gitignore || printf 'crashes/\nlogs/\n' >>fuzz/.gitignore
log=fuzz/logs/$mode.log

cargo_fuzz build $cargo_flags "$name" >"$log" 2>&1 \
    || { tail -n 20 "$log"; echo "run.sh: build failed; log: $log"; exit 2; }

limits="-rss_limit_mb=$FUZZ_RSS_MB -timeout=$FUZZ_TIMEOUT"
if [ "$mode" = replay ]; then
    cargo_fuzz run $cargo_flags "$name" "$input" -- $limits
    exit $?
fi

secs=${1:-60}
case "$secs" in ""|*[!0-9]*) echo "usage: $0 [SECONDS] | --replay FILE" >&2; exit 2 ;; esac
if [ "${FUZZ_EMPTY:-0}" = 1 ]; then
    corpus=$(mktemp -d); seeds=""
else
    corpus=fuzz/corpus/$name; seeds=fuzz/seeds/$name
fi
extra=""
[ -f "fuzz/$name.dict" ] && extra="$extra -dict=$root/fuzz/$name.dict"
[ "$FUZZ_WORKERS" -gt 1 ] && extra="$extra -fork=$FUZZ_WORKERS"

stamp=$(mktemp); sleep 1
start=$(date +%s)
cargo_fuzz run $cargo_flags "$name" "$corpus" $seeds -- $limits -max_total_time="$secs" \
    -max_len="$FUZZ_MAX_LEN" -artifact_prefix="$root/fuzz/crashes/" $extra >>"$log" 2>&1
status=$?
echo "run.sh: fuzzed for $(($(date +%s) - start)) s" | tee -a "$log"
new=$(find fuzz/crashes -type f -newer "$stamp"); rm -f "$stamp"
[ "${FUZZ_EMPTY:-0}" = 1 ] && rm -rf "$corpus"
echo "run.sh: log: $log; FUZZ_SKIP=$FUZZ_SKIP"
if [ -n "$new" ]; then
    echo "run.sh: failing inputs:"; echo "$new"; exit 1
elif [ "$status" -ne 0 ]; then
    tail -n 20 "$log"; echo "run.sh: the fuzzer stopped with status $status and saved no input"; exit 2
fi
echo "run.sh: nothing failed"
