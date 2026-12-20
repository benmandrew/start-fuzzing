# Other languages

| Language | Tool |
| --- | --- |
| Java, Kotlin, Scala | [Jazzer](https://github.com/CodeIntelligenceTesting/jazzer) |
| Swift | `swiftc -sanitize=fuzzer`, with a toolchain from swift.org |
| Ruby | [Ruzzy](https://github.com/trailofbits/ruzzy) |
| OCaml | [Crowbar](https://github.com/stedolan/crowbar), on AFL++ |
| C#, F# | [SharpFuzz](https://github.com/Metalnem/sharpfuzz) |
| Zig | `zig build test --fuzz` |

These are starting points that this skill has not tested. Read the tool's current documentation before you install it, and check that it still has releases.

If there is no coverage-guided fuzzer, use the language's property-testing library. Generate random valid inputs, apply the same checks, and raise the number of cases. It explores less, but a strong check still finds bugs.

The steps stay the same: call the code in-process, choose a check, prove the target with a planted bug, cap the run, and triage.
