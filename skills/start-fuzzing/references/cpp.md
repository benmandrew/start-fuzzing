# C++

Read [c.md](c.md) first. The tools, limits, and sanitisers are the same, and this page covers the differences.

```cpp
#include <fuzzer/FuzzedDataProvider.h>

#include "parser.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    FuzzedDataProvider in(data, size);
    const bool strict = in.ConsumeBool();
    const std::string text = in.ConsumeRemainingBytesAsString();
    try {
        const Value value = parse(text, strict);
        if (parse(print(value), strict) != value) std::abort();
    } catch (const ParseError &) {
    }
    return 0;
}
```

- **`extern "C"`** is required. Without it, the link fails.
- **Catch only the documented exception**, by its exact type. Any other reaches `std::terminate`, and the fuzzer reports it. `catch (...)` and `catch (const std::exception &)` hide bugs.
- **Turn on the standard library's checks.** Without them, reading an empty `std::optional` went unnoticed for 5 million inputs, under both sanitisers.
  - GNU's library: `-D_GLIBCXX_ASSERTIONS`
  - LLVM's library, as on macOS: `-D_LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_DEBUG`
- **Pass raw input as a `std::vector<char>`**, or a `std::string_view` over one. A `std::string` keeps a zero byte after its end, so a read one past the end looks valid. If the function takes a `const std::string &`, you cannot avoid this.
- **Build structured values** with `FuzzedDataProvider`, or with [libprotobuf-mutator](https://github.com/google/libprotobuf-mutator) for a nested grammar.
- **Look for caches.** A `static` map that remembers every input grows until the memory limit stops the run, which looks like a leak.

## Building a project

Compile the whole project with Clang and the sanitisers, in a build folder of its own. Linking a fuzz target to the ordinary build also works, but the fuzzer then sees only the branches of the target itself.

```sh
F="-O1 -g -fsanitize=fuzzer-no-link,address,undefined"
F="$F -fno-sanitize-recover=all -D_GLIBCXX_ASSERTIONS"
cmake -B build-fuzz -DCMAKE_BUILD_TYPE=Debug -DBUILD_FUZZERS=ON \
    -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
    -DCMAKE_C_FLAGS="$F" -DCMAKE_CXX_FLAGS="$F"
cmake --build build-fuzz --target fuzz_parse
```

Add the target behind an option, so that the ordinary build never needs Clang:

```cmake
option(BUILD_FUZZERS "Build the fuzz targets" OFF)
if(BUILD_FUZZERS)
    add_executable(fuzz_parse fuzz/fuzz_parse.cpp)
    target_link_libraries(fuzz_parse PRIVATE parser)
    target_link_options(fuzz_parse PRIVATE -fsanitize=fuzzer)
endif()
```

- **`Debug`** matters, because CMake's other build types define `NDEBUG` and remove every `assert`.
- **If the whole project is slow to build**, compile each source file that it needs with the flags above, then link them with the target and `-fsanitize=fuzzer,address,undefined`.
- **Prebuilt C++ libraries** must use the same standard library as the target. If one has no sanitisers and shares containers with the project, AddressSanitizer can report a false `container-overflow`. Rebuild the library, or set `ASAN_OPTIONS=detect_container_overflow=0` and say so in the report.
