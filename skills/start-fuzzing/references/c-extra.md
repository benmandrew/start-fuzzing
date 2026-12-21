# C: MemorySanitizer and AFL++

Read [c.md](c.md) first.

## Uninitialised memory

AddressSanitizer does not see a read of memory that nothing wrote. MemorySanitizer does, but it is slow. The [LLVM documentation](https://clang.llvm.org/docs/MemorySanitizer.html) puts the slowdown at about three times, and more with `-fsanitize-memory-track-origins`. It works only on Linux, and it cannot be combined with AddressSanitizer. Every library that the code calls, the C++ standard library included, must be built with it too, or it reports false errors.

So do not fuzz with it. After the main run, build a second binary, and run it once over the saved corpus:

```sh
clang -g -O1 -fsanitize=fuzzer,memory -fsanitize-memory-track-origins \
    -fno-sanitize-recover=all -o fuzz_parse_msan fuzz_parse.c parse.c
./fuzz_parse_msan -runs=0 -artifact_prefix=crashes/ corpus/
```

`-runs=0` runs each input in the corpus once and stops. Do this when the code reads structures that a caller fills in, or returns values through pointers.

## AFL++

`afl-clang-fast -fsanitize=fuzzer` builds the same harness. Run it with `afl-fuzz -i seeds -o out -x parse.dict -V 60 -- ./fuzz_parse`.

AFL++ sees a crash only when the target is stopped by a signal, so both sanitisers must abort:

```sh
export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_stack_use_after_return=1:max_malloc_fill_size=1073741824
export UBSAN_OPTIONS=halt_on_error=1:abort_on_error=1:symbolize=0
```

Without the second line, AFL++ may not see undefined behaviour. For the details that matter in C, read "[Tips for more effective fuzz testing with AFL++](https://nullprogram.com/blog/2025/02/05/)".
