# Rust

`templates/cargo-fuzz/run.sh` holds the commands below, with the limits. Copy it to `fuzz/run.sh`, with `templates/replay.sh`, and edit the lines marked `EDIT`.

Use [cargo-fuzz](https://github.com/rust-fuzz/cargo-fuzz), which needs a nightly compiler.

```sh
cargo install cargo-fuzz
cargo fuzz init --fuzzing-workspace=true
cargo fuzz add parse
```

```rust
#![no_main]
use libfuzzer_sys::fuzz_target;

fuzz_target!(|data: &[u8]| {
    if let Ok(text) = std::str::from_utf8(data) {
        if let Ok(value) = mycrate::parse(text) {
            assert_eq!(mycrate::parse(&value.to_string()), Ok(value));
        }
    }
});
```

```sh
cargo +nightly fuzz run parse -- -max_total_time=60 -rss_limit_mb=1024 \
    -timeout=5 -max_len=256 -dict=fuzz/parse.dict
```

- **`cargo +nightly`** overrides a toolchain that the project pins in `rust-toolchain.toml`.
- **A crash stops the run**, and its input is saved in `fuzz/artifacts/parse/`. To carry on past a known bug, skip its inputs as [triage.md](triage.md) describes.
- **Thread pools** slow a small target. If the code uses Rayon, set `RAYON_NUM_THREADS=1`.
- **A panic is a crash.** In safe Rust, look for overflow, indexing, slicing inside a character, `unwrap`, and unbounded allocation. cargo-fuzz turns on debug assertions and overflow checks, so an overflow panics here and wraps in an ordinary release build. Check which applies before you report it.
- **Always give a dictionary.** The compiler merges comparisons against short byte strings, which hides them from the fuzzer. A toy that tests for `FUZ` found nothing in 29 million inputs, and needed a dictionary to get past it.
- **Structured input**: `cargo add arbitrary --features derive` in `fuzz/`, derive `Arbitrary`, and take the type as the closure's argument.
- **Private functions**: call the public function above them. If a module stands alone, the target can include its file with `#[path = "../../src/lexer.rs"] mod lexer;`, which reaches its `pub` functions even when the module is private. Anything else, such as exposing a function behind `#[cfg(fuzzing)]`, changes the project's code, so ask first.
- **No `unsafe` in the crate or its dependencies**: `--sanitizer none` runs faster.
- **Dependencies are instrumented too**, because cargo-fuzz sets its flags for every crate. Call your own code below the dependency where you can.

Minimise with `cargo fuzz tmin parse <crash>`, shrink the corpus with `cargo fuzz cmin parse`, and see coverage as [coverage-report.md](coverage-report.md) describes.

A project that uses `proptest` can keep its properties there for every test run, and call the same check from a fuzz target.
