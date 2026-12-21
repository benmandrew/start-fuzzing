#!/usr/bin/env bash
# fuzz/run.sh [SECONDS]      build the target, then fuzz for SECONDS (default 60)
# fuzz/run.sh --replay FILE  build the target, then run one input
# Engine: Atheris, for Python. Tested with Atheris 3.0.0 and Python 3.13.
# The interface is in the start-fuzzing skill, step 4. Edit the lines marked EDIT.
#
# Settings, from the environment:
#   FUZZ_SKIP     checks to turn off, by name, comma-separated. Fuzzing defaults to
#                 skip_default below; replay defaults to none. FUZZ_SKIP= turns all on.
#   FUZZ_EMPTY=1  start from nothing: no seeds and no saved corpus (step 5)
#   FUZZ_WORKERS  workers (default 1)
#   FUZZ_RSS_MB, FUZZ_TIMEOUT, FUZZ_MAX_LEN   limits for each worker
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

# EDIT: the target's name, and one skip name for each finding reported but not fixed.
name=parse
skip_default=""

# EDIT: the folder that holds the package. It goes first on PYTHONPATH, so that
# a copy of the project (step 5) imports its own code and not an installed one.
src=src
export PYTHONPATH="$root/$src${PYTHONPATH:+:$PYTHONPATH}"
python=${FUZZ_PYTHON:-python3}
export PYTHONDONTWRITEBYTECODE=1  # leave no __pycache__ in the project
target=fuzz/fuzz_$name.py
build() {
    "$python" -c "import ast, atheris, sys; ast.parse(open(sys.argv[1]).read())" "$target"
}

: "${FUZZ_WORKERS:=1}" "${FUZZ_RSS_MB:=1024}" "${FUZZ_TIMEOUT:=5}" "${FUZZ_MAX_LEN:=256}"
if [ "$mode" = replay ]; then : "${FUZZ_SKIP=}"; else : "${FUZZ_SKIP=$skip_default}"; fi
export FUZZ_SKIP
ulimit -c 0 2>/dev/null
mkdir -p fuzz/crashes fuzz/logs "fuzz/corpus/$name" "fuzz/seeds/$name"
[ -f fuzz/.gitignore ] || printf 'corpus/\ncrashes/\nlogs/\n__pycache__/\n' >fuzz/.gitignore
log=fuzz/logs/$mode.log

build >"$log" 2>&1 || { tail -n 20 "$log"; echo "run.sh: build failed; log: $log"; exit 2; }

limits="-rss_limit_mb=$FUZZ_RSS_MB -timeout=$FUZZ_TIMEOUT"
if [ "$mode" = replay ]; then
    "$python" "$target" $limits "$input"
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
[ -f "fuzz/$name.dict" ] && extra="$extra -dict=fuzz/$name.dict"
if [ "$FUZZ_WORKERS" -gt 1 ]; then
    echo "run.sh: this template runs one worker; libFuzzer's -fork is untested with Atheris" >&2; exit 2
fi

stamp=$(mktemp); sleep 1
start=$(date +%s)
"$python" "$target" $limits -max_total_time="$secs" -max_len="$FUZZ_MAX_LEN" \
    -artifact_prefix=fuzz/crashes/ $extra "$corpus" $seeds >>"$log" 2>&1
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
