#!/usr/bin/env bash
# Usage: replay.sh WORKDIR, where WORKDIR is new or empty
# Clones the projects at the commits in projects.txt, and reproduces the bugs
# that the article describes without a fuzzer. Fails if any bug is missing.
# Needs git, cargo, Python 3, and a C compiler. If nasm is installed, it also
# assembles the files that nasfmt writes.
# shellcheck disable=SC2329  # The project functions are called by name.
set -euo pipefail
unset PYTHONPATH
export PYTHONDONTWRITEBYTECODE=1

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"
work=$(cd "$1" && pwd)

clone() {
    local url commit
    read -r _ url commit < <(grep "^$1 " "$here/projects.txt")
    git clone --quiet "$url" "$work/$1"
    git -C "$work/$1" checkout --quiet --detach "$commit"
}

# expect NAME WANTED GOT
expect() {
    if [ "$2" = "$3" ]; then
        printf 'reproduced: %s\n' "$1"
    else
        printf 'NOT reproduced: %s\n  wanted: %s\n  got:    %s\n' "$1" "$2" "$3"
        return 1
    fi
}

# nasfmt_case INPUT OUTPUT EFFECT, where EFFECT is what the new text does in
# NASM: "breaks", or "differs" if it assembles to other bytes.
nasfmt_case() {
    local dir got
    dir=$(mktemp -d "$work/case.XXXXXX")
    printf '%s\n' "$1" >"$dir/in.s"
    "$work/nasfmt/target/release/nasfmt" "$dir/in.s" >"$dir/out.s"
    got=$(tr -s ' ' <"$dir/out.s")
    expect "nasfmt:$(tail -1 "$dir/in.s" | tr -s ' ')" "$2" "$got"
    command -v nasm >/dev/null || return 0
    nasm -f bin -o "$dir/in.bin" "$dir/in.s" 2>/dev/null
    local effect=same
    if ! nasm -f bin -o "$dir/out.bin" "$dir/out.s" 2>/dev/null; then
        effect=breaks
    elif ! cmp -s "$dir/in.bin" "$dir/out.bin"; then
        effect=differs
    fi
    expect "nasfmt: and in NASM it $3" "$3" "$effect"
}

nasfmt() {
    clone nasfmt
    cargo build --quiet --release --manifest-path "$work/nasfmt/Cargo.toml"
    nasfmt_case $'bits 64\nnear_f:\n    ret\n    call near_f' \
        $'bits 64\nnear_f:\n ret\n call near _f' breaks
    nasfmt_case '    dd 7//2' ' dd 7 / / 2' breaks
    nasfmt_case $'bits 32\n    MyLoop:\n    dec ecx\n    jnz MyLoop' \
        $'bits 32\n myloop:\n dec ecx\n jnz MyLoop' breaks
    nasfmt_case '    db "\", "a-b"' ' db "\", "a - b"' differs
}

CEGIW() {
    clone CEGIW
    python3 -m venv "$work/CEGIW.venv"
    "$work/CEGIW.venv/bin/pip" install --quiet --disable-pip-version-check \
        -r "$work/CEGIW/requirements.txt"
    cd "$work/CEGIW"
    PYTHONPATH=. "$work/CEGIW.venv/bin/python" "$here/replay/intervals.py" \
        >"$work/CEGIW.out"
    sed 's/^/CEGIW /' "$work/CEGIW.out"
    expect "CEGIW: five wrong answers and an error" 6 "$(grep -c '^wrong' "$work/CEGIW.out")"
}

bf() {
    clone bf
    cd "$work/bf"
    cc -O1 -w -Isrc -o "$work/bfi" \
        src/main_bfi.c src/interp.c src/ir.c src/read.c
    local got status
    printf '[-<+>]' >"$work/skip.b"
    got=$("$work/bfi" "$work/skip.b" 2>&1) || true
    expect 'bf: [-<+>] should do nothing' \
        'Error: tape pointer out of bounds' "$got"
    printf '<>' >"$work/left.b"
    status=0
    "$work/bfi" "$work/left.b" || status=$?
    expect 'bf: <> should leave the tape' 0 "$status"
}

stratos() {
    clone stratos
    cp -R "$here/replay/stratos" "$work/stratos.replay"
    cd "$work/stratos.replay"
    sed -i.bak "s#\.\./stratos/#$work/stratos/#" Cargo.toml
    local got
    got=$(cargo run --quiet --release)
    expect 'stratos: refuses its own save' 'refused: the saved state is invalid' \
        "${got%%: an engineer*}"
}

wayfare() {
    clone wayfare
    python3 -m venv "$work/wayfare.venv"
    "$work/wayfare.venv/bin/pip" install --quiet --disable-pip-version-check \
        'duckdb>=1.1,<2' 'requests>=2.32'
    cd "$work/wayfare"
    expect 'wayfare: a loop and its reverse stay separate' 2 \
        "$(PYTHONPATH=. "$work/wayfare.venv/bin/python" "$here/replay/road_loop.py")"
}

pids=()
for project in nasfmt CEGIW bf stratos wayfare; do
    "$project" >"$work/$project.log" 2>&1 &
    pids+=($!)
done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
cat "$work"/{nasfmt,CEGIW,bf,stratos,wayfare}.log
exit "$failed"
