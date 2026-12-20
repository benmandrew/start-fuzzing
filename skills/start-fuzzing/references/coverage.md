# Reaching more code

Find the first branch that the fuzzer never passes, and ask what input it wants. Use a coverage report over the corpus, not a guess.

## Getting the report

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

## It wants an exact value

A keyword, magic number, or tag. Fuzzers learn these by watching comparisons, and that fails for substring searches, regular expressions, set and map lookups, and comparisons that the compiler merges.

Give them a dictionary, as [dictionary.md](dictionary.md) describes. If there is one already, add the token that this branch wants.

Keep comparison feedback on. libFuzzer has it by default. AFL++ calls it CmpLog, and needs a second binary built with `AFL_LLVM_CMPLOG=1` and passed with `-c`.

## It wants a checksum or a signature

No fuzzer guesses these. Compute the right value in the harness. Skipping the check in the fuzzing build also works, but it changes the project's code, so ask first.

## It wants structure

If most inputs fail in the first lines of the parser, build a valid value from the bytes: read a choice, a length, then each field. Most tools help: `arbitrary` in Rust, `FuzzedDataProvider` in C++, Python, and Jazzer.js, and typed arguments in Go. Keep a second mode on raw bytes, because structure hides bugs in the parser.

For text with a strict outer layer, such as a required header or a closing section, wrap the fuzzed text in a valid one. Let the first byte choose between wrapped and raw:

```
wrapped:  "INFO { ... } MAIN { GUARANTEE { " + input + " } }"
raw:      input
```

On one parser, raw bytes with a dictionary missed a planted bug twice in 60 s. Wrapped, the fuzzer found it in about a second.

For a list of fields, such as a query string, headers, or a CSV row, write a custom mutator that adds, drops, and changes whole fields: `LLVMFuzzerCustomMutator` in C and C++, `custom_mutator` in Atheris, `fuzz_mutator!` in Rust. Changes to single bytes rarely leave two fields valid at once. On one query string, the default mutator missed a planted bug in 5.7 million inputs, and a field mutator found it in 3,967.

## It wants a sequence of calls

Treat the bytes as a list of operations on one object, such as insert, remove, and look up. Check the invariant after each. Compare against a simple model if there is one.

## It wants a large input

Make the limit smaller in the fuzzing build, with a compiler flag or a setting if the project has one. Ask first if it needs a change to the project's code. A buffer of 16 bytes overflows much sooner than one of 64 KiB, and its bugs usually exist at full size too. Confirm each finding at the real size.

## Dependencies

Code without instrumentation still runs, but it adds no coverage, so the fuzzer does not chase it. Leave dependencies uninstrumented. Add one when its internal states decide whether the user's code is right, as with a parser that the code must agree with. Expect to lose speed.

## Keeping the corpus small

Merge it into a new folder, which keeps one input for each piece of coverage:

```sh
mkdir merged && ./target -merge=1 merged corpus
```

`cargo fuzz cmin` and `afl-cmin` do the same.
