# Rust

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
- **Run past a crash** with `-fork=1 -ignore_crashes=1` after the `--`. Each one is saved in `fuzz/artifacts/parse/`. Replay them one at a time, because the fuzzer saves the same bug many times.
- **Thread pools** slow a small target. If the code uses Rayon, set `RAYON_NUM_THREADS=1`.
- **A panic is a crash.** In safe Rust, look for overflow, indexing, slicing inside a character, `unwrap`, and unbounded allocation. cargo-fuzz turns on debug assertions and overflow checks, so an overflow panics here and wraps in an ordinary release build. Check which applies before you report it.
- **Always give a dictionary.** The compiler merges comparisons against short byte strings, which hides them from the fuzzer. A toy that tests for `FUZ` found nothing in 29 million inputs, and needed a dictionary to get past it.
- **Structured input**: `cargo add arbitrary --features derive` in `fuzz/`, derive `Arbitrary`, and take the type as the closure's argument.
- **Private functions**: expose them behind `#[cfg(fuzzing)]`, which cargo-fuzz sets.
- **No `unsafe` in the crate or its dependencies**: `--sanitizer none` runs faster.
- **Dependencies are instrumented too**, because cargo-fuzz sets its flags for every crate. Call your own code below the dependency where you can.

Minimise with `cargo fuzz tmin parse <crash>`, shrink the corpus with `cargo fuzz cmin parse`, and see coverage with `cargo fuzz coverage parse`.

A project that uses `proptest` can keep its properties there for every test run, and call the same check from a fuzz target.
