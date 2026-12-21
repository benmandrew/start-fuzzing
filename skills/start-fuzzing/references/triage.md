# Triage

Work through each distinct crash in this order.

1. **Replay it** on its own. If it does not fail again, the target keeps state between inputs. Fix that first, because nothing it reports can be trusted.
2. **Group by cause.** Use the top frames in the project's code and the message. Many inputs often share one bug.
3. **Minimise it.** Accept a smaller input only if it fails with the same message, or the search can drift to another bug.
4. **Find the caller.** Trace back from the function to a public entry point. Write down the path, and the input at the entry point that causes the crash. Better still, reproduce it through that entry point with no fuzzer.
5. **Look for it in the project.** Search the documentation, the comments, the changelog, and the open issues for the function and for the behaviour. The authors may have decided on it already, and handled the result somewhere else.
6. **Classify it.**

| Class | Evidence |
| --- | --- |
| Confirmed bug | A public entry point reproduces it, or the function breaks its own documented promise |
| Harness error | The harness broke a precondition, or sent bytes that no caller can send, such as a zero byte to a function that takes a C string. Or it left out setup, reused state, or misread an allowed result |
| Known limit | The project already describes it. Quote where, and do not count it as a bug |
| Unconfirmed | None of these, so say what is missing |

A missing precondition in the documentation is not proof of a bug. Read the callers and the tests to see what they assume.

Timeouts and memory failures need a second look. Check whether the input is slow without sanitisers, and whether the code has a limit that the harness skipped.

## Carrying on past a known bug

Most fuzzers stop at the first crash, so one bug hides the rest. A mode that ignores crashes, such as `-ignore_crashes=1`, does not help, because it saves the same bug hundreds of times and buries any new one. Once a bug is reported and not yet fixed, skip its inputs and run again:

1. If a target has several checks, give each a short fixed name, and print the name when it fails. The environment variable `FUZZ_SKIP=round-trip,no-repeats` can then turn off the one that is known to fail. Put the name in `skip_default` in `fuzz/run.sh`, so that every run skips it. `fuzz/replay.sh` skips nothing, so it still shows the bug.
2. If that would turn off too much, or the crash is inside the code, skip the narrowest class of inputs that reaches the bug. Put it behind a name as well, with a comment that names the finding.
3. List every skip in the report, since a second bug behind it stays hidden.
4. Remove the skip with the fix.

## If the user wants a fix

1. Add the minimised input as a regression test in the project's ordinary test suite. Watch it fail.
2. Fix the cause, then watch it pass.
3. Remove any skip for it, and run the target again for a minute, since one fix often uncovers the next bug.
4. Keep the input in the seed corpus.

## If the user wants a test suite

Once the bugs are fixed, the corpus is a set of small, unusual inputs that between them reach everything the fuzzer did. Minimise it, sort the inputs into valid and invalid, and have the user agree with how the code treats each. Then save them with their expected results, and run them as ordinary tests. They need no fuzzer, so they also check other platforms and compilers.
