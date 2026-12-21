# Other languages

| Language | Tool | Tested version |
| --- | --- | --- |
| Java, Kotlin, Scala | [Jazzer](https://github.com/CodeIntelligenceTesting/jazzer) | 0.30.0 |
| Swift | `swiftc -sanitize=fuzzer`, with a toolchain from swift.org | 6.4.4 |
| Ruby | [Ruzzy](https://github.com/trailofbits/ruzzy) | 0.8.0 |
| OCaml | [Crowbar](https://github.com/stedolan/crowbar), on AFL++ | 0.2.2 |
| C#, F# | [SharpFuzz](https://github.com/Metalnem/sharpfuzz), on AFL++ | 2.3.0 |
| Zig | `zig build test --fuzz` | 0.17.1 |

On 21 December 2026, each tool found a planted bug in a small target: a crash when the input starts with `FUZ!`. The tests ran on arm64 Linux in Docker, with a cap of 300 seconds. Read the tool's current documentation before you install it, and check that it still has releases.

Pitfalls the tests found:

- **Swift.** After a crash, the Swift runtime's backtracer can hang, so libFuzzer never writes the crashing input. In one test it hung for 44 minutes. Run the target with `SWIFT_BACKTRACE=enable=no`.
- **Ruby.** Build the gem with Clang, as Ruzzy's README says, and run it with `LD_PRELOAD` set to `Ruzzy::ASAN_PATH`. libFuzzer reports an uncaught Ruby exception as "fuzz target exited".
- **OCaml.** Crowbar needs a compiler switch with `ocaml-option-afl`. Building that switch failed with 2.5 GB of memory and the default number of jobs, and worked with 5 GB and `OPAMJOBS=2`. AFL++ took 199 seconds to find the planted bug.
- **C#.** Run `sharpfuzz` on the library's DLL after `dotnet publish`, then run `afl-fuzz` with `AFL_SKIP_BIN_CHECK=1`.
- **Zig.** In 0.17, a fuzz test receives a `*std.testing.Smith`, not a byte slice. Get bytes with `smith.slice(&buf)`. `zig build test --fuzz` saves a crash to `.zig-cache/f/crash` and keeps running, so cap it with `timeout`. A stale `.zig-cache` can abort the fuzzer with "incompatible existing coverage file". Delete the cache and run it again.
- **AFL++ in a container.** Set `AFL_SKIP_CPUFREQ=1` and `AFL_I_DONT_CARE_ABOUT_MISSING_CRASHES=1`, because the container cannot change the host's settings.

If there is no coverage-guided fuzzer, use the language's property-testing library. Generate random valid inputs, apply the same checks, and raise the number of cases. It explores less, but a strong check still finds bugs.

The steps stay the same: call the code in-process, choose a check, prove the target with a planted bug, cap the run, and triage.
