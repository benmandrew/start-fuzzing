# Getting a coverage report

Each of these runs the saved corpus once, then lists what it reached. libFuzzer's `-print_coverage=1` is quicker, but it leaves out small functions that the compiler merged into their callers.

**C and C++.** Build the target again without sanitisers. Clang, `llvm-profdata`, and `llvm-cov` must come from the same LLVM:

```sh
clang -g -O1 -fsanitize=fuzzer -fprofile-instr-generate -fcoverage-mapping \
    -o cov_parse fuzz_parse.c parse.c
LLVM_PROFILE_FILE=cov.profraw ./cov_parse -runs=0 corpus/
llvm-profdata merge -o cov.profdata cov.profraw
llvm-cov report ./cov_parse -instr-profile=cov.profdata -show-functions parse.c
```

`llvm-cov show` takes the same arguments without `-show-functions`, and marks each line.

**Rust.** `cargo fuzz coverage` writes only the data, and `llvm-cov` reads it. Both need `rustup component add --toolchain nightly llvm-tools`:

```sh
cargo +nightly fuzz coverage parse
bin=$(find . -path '*/coverage/*/release/parse' -type f | head -1)
"$(find "$(rustc +nightly --print sysroot)" -name llvm-cov | head -1)" report "$bin" \
    -instr-profile=fuzz/coverage/parse/coverage.profdata -show-functions src/lib.rs
```

**Go.** Copy the inputs from the cache into `testdata` in a temporary copy of the project, because an ordinary test run does not read the cache:

```sh
mkdir -p parser/testdata/fuzz/FuzzParse
cp "$(go env GOCACHE)"/fuzz/<module>/parser/FuzzParse/* parser/testdata/fuzz/FuzzParse/
go test -run='^FuzzParse$' -coverprofile=cover.out ./parser
go tool cover -func=cover.out
```

**Python.** Install `coverage`. Use `-atheris_runs`, because with `-runs` the process exits before the data is saved:

```sh
python -m coverage run --source=mypackage fuzz_parser.py \
    -atheris_runs=$(($(ls corpus | wc -l) + 1)) corpus/
python -m coverage report -m
```

**JavaScript.** Add `--coverage --coverageReporters=text` before the `--`, and `-runs=0` after it.

Python and JavaScript list the lines that were missed, so a function ran if a line in its body is not among them.
