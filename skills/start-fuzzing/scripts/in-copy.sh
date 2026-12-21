#!/usr/bin/env bash
# Run a command in a temporary copy of the project, with an optional patch applied
# to the copy only. Use it to plant a bug (step 5) or to try assertions (step 8),
# so that the user's code never holds the change, even if the session stops.
#
# Usage: in-copy.sh [-p PATCH] [-C PROJECT_DIR] -- COMMAND [ARG...]
#   PATCH is a diff that `git apply` accepts, such as the output of `git diff`.
#   COMMAND runs from the root of the copy, for example: fuzz/run.sh 60
#
# Prints the command's exit status, how long it ran, and any file it wrote in
# fuzz/crashes/. Copies its output to fuzz/logs/in-copy.log in the real project,
# and those files to fuzz/logs/in-copy-crashes/.
# Deletes the copy on exit, then prints `git status --short` for the real project.
# Exits with the command's status, or 2 if the copy or the patch failed.
set -u
patch=""
project=.
while [ $# -gt 0 ]; do
    case "$1" in
        -p) patch=$2; shift 2 ;;
        -C) project=$2; shift 2 ;;
        --) shift; break ;;
        *) echo "in-copy: unknown option $1" >&2; exit 2 ;;
    esac
done
[ $# -gt 0 ] || { echo "usage: in-copy.sh [-p PATCH] [-C DIR] -- COMMAND [ARG...]" >&2; exit 2; }

root=$(cd "$project" && git rev-parse --show-toplevel 2>/dev/null) \
    || { echo "in-copy: $project is not in a git project" >&2; exit 2; }
if [ -n "$patch" ]; then
    case "$patch" in /*) ;; *) patch="$PWD/$patch" ;; esac
    [ -r "$patch" ] || { echo "in-copy: cannot read $patch" >&2; exit 2; }
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/in-copy.XXXXXX") || exit 2
copy="$tmp/$(basename "$root")"
cleanup() {
    rm -rf "$tmp"
    echo "copy deleted"
    echo "git status of $root:"
    git -C "$root" status --short | head -n 30
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# Copy everything but .git: build outputs and installed packages save a rebuild.
mkdir -p "$copy"
(cd "$root" && tar -cf - --exclude=./.git .) | (cd "$copy" && tar -xf -) \
    || { echo "in-copy: copy failed" >&2; exit 2; }
echo "copy: $copy ($(du -sk "$copy" | cut -f1) KB)"

if [ -n "$patch" ]; then
    (cd "$copy" && git apply --whitespace=nowarn "$patch") \
        || { echo "in-copy: the patch does not apply" >&2; exit 2; }
    echo "patch applied to the copy: $(grep -c '^+++ ' "$patch") file(s)"
fi

stamp="$tmp/stamp"
touch "$stamp"
sleep 1  # file times can have one-second resolution
start=$(date +%s)
mkdir -p "$root/fuzz/logs"
log="$root/fuzz/logs/in-copy.log"
(cd "$copy" && "$@") >"$log" 2>&1
status=$?
end=$(date +%s)
# A run.sh from the skill's templates writes the fuzzer's output to fuzz/logs/.
for f in "$copy"/fuzz/logs/*.log; do
    [ -f "$f" ] && [ "$f" -nt "$stamp" ] || continue
    printf '\n==== %s, from the copy\n' "${f#"$copy"/}" >>"$log"
    cat "$f" >>"$log"
done

echo "command: $*"
echo "status: $status"
echo "seconds: $((end - start)) (build and run)"
echo "log: $log"
if [ -d "$copy/fuzz/crashes" ]; then
    new=$(find "$copy/fuzz/crashes" -type f -newer "$stamp" | sed "s|^$copy/||")
    if [ -n "$new" ]; then
        # Keep them, since the copy is about to go. A real bug can turn up here too.
        kept="$root/fuzz/logs/in-copy-crashes"
        rm -rf "$kept"; mkdir -p "$kept"
        echo "$new" | while IFS= read -r f; do cp "$copy/$f" "$kept/"; done
        echo "new files in fuzz/crashes, kept in $kept:"
        echo "$new" | head -n 10
    else
        echo "new files in fuzz/crashes: none"
    fi
fi
exit "$status"
