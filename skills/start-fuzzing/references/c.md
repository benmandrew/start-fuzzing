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
- **A large project**: build the library with `-fsanitize=fuzzer-no-link,address,undefined`, and link the target with `-fsanitize=fuzzer,address,undefined`.

Stricter AddressSanitizer settings find more:

```sh
export ASAN_OPTIONS=detect_stack_use_after_return=1:max_malloc_fill_size=1073741824
```

Choose what to instrument with `-fsanitize-coverage-allowlist=<file>` or `-fsanitize-coverage-ignorelist=<file>`.

Replay a crash with `./fuzz_parse crashes/crash-<hash>`. Minimise it with `./fuzz_parse -minimize_crash=1 -max_total_time=60 crashes/crash-<hash>`.

## AFL++

`afl-clang-fast -fsanitize=fuzzer` builds the same harness. Run it with `afl-fuzz -i seeds -o out -x parse.dict -V 60 -- ./fuzz_parse`. Set `ASAN_OPTIONS` to include `abort_on_error=1:symbolize=0`, which it requires. For the details that matter in C, read "[Tips for more effective fuzz testing with AFL++](https://nullprogram.com/blog/2025/02/05/)".
