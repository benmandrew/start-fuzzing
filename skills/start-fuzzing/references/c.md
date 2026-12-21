# C

Use libFuzzer, which comes with Clang. Apple's Clang leaves it out, so on macOS use `$(brew --prefix llvm)/bin/clang`. Use AFL++ when the project builds only with GCC, or for long runs on many cores.

```c
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    char *text = malloc(size + 1);
    if (!text) return 0;
    memcpy(text, data, size);
    text[size] = '\0';
    parse(text);
    free(text);
    return 0;
}
```

```sh
clang -g -O1 -fsanitize=fuzzer,address,undefined \
    -fno-sanitize-recover=all -o fuzz_parse fuzz_parse.c parse.c
mkdir -p corpus crashes seeds
./fuzz_parse -max_total_time=60 -rss_limit_mb=1024 -timeout=5 \
    -artifact_prefix=crashes/ -max_len=256 -dict=parse.dict corpus/ seeds/
```

New inputs go to the first folder. Crashes go to the folder in `-artifact_prefix`, whose final slash matters. libFuzzer exits at once if a folder or the dictionary is missing, so leave out `-dict` until you have written one.

- **Copy the input** into a block of exactly its size. AddressSanitizer then sees a read one byte past the end.
- **A zero byte** ends a C string early, so the check and the code can disagree about the length. Skip inputs that hold one, unless callers can send them.
- **Without `-fno-sanitize-recover=all`**, undefined behaviour prints a message and carries on.
- **Leave `NDEBUG` unset**, so that assertions run.
- **Code that calls `exit`** stops the fuzzer. Call a function below that point.
- **A static function or a tangled build**: `#include` the `.c` file in the harness. Put `#define main old_main` before it if it has a `main`.
- **Reset globals and statics** at the top of the function.
- **A large fixed buffer**, such as `char line[65536]`, needs an input that long before the code that handles a full buffer runs. Make it small, such as 16, in the fuzzing build. If the source sets the size with `#ifndef`, define it in the harness. Otherwise change it only in a temporary copy, or ask first. Then make each crash's input longer until it also fails at the real size. One that fails only at the small size is a harness error.
- **A function that opens a path** can read the input from a file in memory. Its path never reaches the disk:

  ```c
  #define _GNU_SOURCE
  #include <stdio.h>
  #include <sys/mman.h>
  #include <unistd.h>

  int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
      static int fd = -1;
      static char path[32];
      if (fd < 0) {
          fd = memfd_create("fuzz", 0);
          snprintf(path, sizeof path, "/proc/self/fd/%d", fd);
      }
      ftruncate(fd, 0);
      pwrite(fd, data, size, 0);
      load(path);
      return 0;
  }
  ```

  `memfd_create` is Linux only. Elsewhere, create one file with `mkstemp` in a temporary folder, and write each input to it. Pass the file descriptor itself if the function takes one. For a function that takes a `FILE *`, open the copied input with `fmemopen(text, size, "r")`, and `fclose` it after the call. Skip empty inputs, because some C libraries refuse a size of zero.
- **A large project**: build the library with `-fsanitize=fuzzer-no-link,address,undefined`, and link the target with `-fsanitize=fuzzer,address,undefined`.

Stricter AddressSanitizer settings find more:

```sh
export ASAN_OPTIONS=detect_stack_use_after_return=1:max_malloc_fill_size=1073741824
```

Choose what to instrument with `-fsanitize-coverage-allowlist=<file>` or `-fsanitize-coverage-ignorelist=<file>`.

Replay a crash with `./fuzz_parse crashes/crash-<hash>`. Minimise it with `./fuzz_parse -minimize_crash=1 -max_total_time=60 crashes/crash-<hash>`.

## Leaks

LeakSanitizer runs with AddressSanitizer on Linux, and libFuzzer reports a leak as a crash. It is off on macOS. A target that runs clean on a Mac can therefore fail on Linux. Free what the harness allocates, and replay the corpus on Linux or in Docker before you call a target clean. If the project keeps memory until exit on purpose, report that as a known limit before you add `-detect_leaks=0`.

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
