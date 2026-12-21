#!/usr/bin/env bash
# Print a short inventory of a git project for steps 1 and 2 of the skill.
# Usage: survey.sh [PROJECT_DIR] [DEPTH]
# DEPTH is how many folder levels to group the line counts by (default 2).
# It only reads files. Output is tab-separated, in sections that start with "## ".
set -u
dir=${1:-.}
depth=${2:-2}
cd "$dir" || exit 2
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "survey: $dir is not a git project" >&2; exit 2; }
export LC_ALL=C

files=$(mktemp)
trap 'rm -f "$files"' EXIT
# Tracked files, and new files that git does not ignore. Skip vendored code.
git ls-files -co --exclude-standard \
    | grep -vE '(^|/)(vendor|third_party|node_modules|\.git)/' >"$files"

lang_of() {
    case "$1" in
        c|h) echo C ;;
        cc|cpp|cxx|hh|hpp|hxx) echo C++ ;;
        rs) echo Rust ;;
        go) echo Go ;;
        py|pyi) echo Python ;;
        js|mjs|cjs|jsx) echo JavaScript ;;
        ts|tsx|mts|cts) echo TypeScript ;;
        java) echo Java ;;
        kt|kts) echo Kotlin ;;
        scala) echo Scala ;;
        swift) echo Swift ;;
        rb) echo Ruby ;;
        ml|mli) echo OCaml ;;
        cs) echo 'C#' ;;
        fs) echo 'F#' ;;
        zig) echo Zig ;;
        hs) echo Haskell ;;
        *) echo "" ;;
    esac
}

# One line per file: extension, lines, path. Binary files count as 0 lines.
counts=$(mktemp)
trap 'rm -f "$files" "$counts"' EXIT
while IFS= read -r f; do
    [ -f "$f" ] || continue
    base=${f##*/}
    case "$base" in ?*.*) ext=${base##*.} ;; *) ext=- ;; esac
    if grep -Iq . "$f" 2>/dev/null; then n=$(wc -l <"$f" | tr -d ' '); else n=0; fi
    printf '%s\t%s\t%s\n' "$ext" "$n" "$f"
done <"$files" >"$counts"

echo "## languages (files, lines; unknown extensions listed by extension)"
cut -f1,2 "$counts" | awk -F'\t' '{ f[$1]++; l[$1]+=$2 } END { for (e in f) printf "%s\t%d\t%d\n", e, f[e], l[e] }' \
    | sort -t"$(printf '\t')" -k3,3nr \
    | while IFS="$(printf '\t')" read -r ext n lines; do
        lang=$(lang_of "$ext")
        [ "$lines" -gt 0 ] || continue
        [ "$ext" = - ] && lang="(no extension)"
        printf '%s\t%s\t%s\n' "${lang:-.$ext}" "$n" "$lines"
    done | head -n 15

echo "## build files"
grep -E '(^|/)(Cargo\.toml|go\.mod|package\.json|pyproject\.toml|setup\.py|setup\.cfg|CMakeLists\.txt|Makefile|GNUmakefile|meson\.build|configure\.ac|configure|BUILD|BUILD\.bazel|WORKSPACE|MODULE\.bazel|build\.gradle(\.kts)?|pom\.xml|[^/]*\.cabal|dune-project|Package\.swift|build\.zig|[^/]*\.csproj|Gemfile|tsconfig\.json|rust-toolchain(\.toml)?)$' "$files" \
    | awk -F/ '{ print NF-1 "\t" $0 }' | sort -n | cut -f2 | head -n 20

echo "## existing fuzzing (files that mention a fuzzer or property-test library)"
grep -E '(^|/)fuzz(ing)?/' "$files" | head -n 10
tr '\n' '\0' <"$files" | xargs -0 grep -lIE 'LLVMFuzzerTestOneInput|func Fuzz[A-Z]|fuzz_target!|atheris|jazzer|proptest|hypothesis|fast-check|AFL_|honggfuzz|cargo-fuzz|go-fuzz' 2>/dev/null \
    | grep -vE '(^|/)(README|CHANGELOG|LICENSE)|\.(md|rst|txt|adoc)$' | head -n 20
grep -E '(^|/)PROGRESS\.md$' "$files" | sed 's/^/record: /'

echo "## folders (depth $depth): source lines, source files, commits that mention a fix"
awk -F'\t' -v d="$depth" '
    $1 ~ /^(c|h|cc|cpp|cxx|hh|hpp|hxx|rs|go|py|pyi|js|mjs|cjs|jsx|ts|tsx|mts|cts|java|kt|kts|scala|swift|rb|ml|mli|cs|fs|zig|hs)$/ {
        n = split($3, p, "/"); k = (n - 1 < d) ? n - 1 : d
        key = "."; for (i = 1; i <= k; i++) key = (i == 1 ? p[1] : key "/" p[i])
        l[key] += $2; f[key]++
    }
    END { for (k in l) printf "%s\t%d\t%d\n", k, l[k], f[k] }' "$counts" \
    | sort -t"$(printf '\t')" -k2,2nr | head -n 30 \
    | while IFS="$(printf '\t')" read -r path lines nfiles; do
        fixes=$(git log --oneline -i --grep=fix -- "$path" 2>/dev/null | wc -l | tr -d ' ')
        printf '%s\t%s\t%s\t%s\n' "$path" "$lines" "$nfiles" "$fixes"
    done

echo "## largest source files (lines)"
awk -F'\t' '$1 ~ /^(c|h|cc|cpp|cxx|hh|hpp|hxx|rs|go|py|js|mjs|cjs|jsx|ts|tsx|mts|cts|java|kt|scala|swift|rb|ml|cs|fs|zig|hs)$/ { print $2 "\t" $3 }' "$counts" \
    | sort -t"$(printf '\t')" -k1,1nr | head -n 15
