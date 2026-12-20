# Making a target faster

Measure first: libFuzzer prints `exec/s`, and Go prints `execs: n (n/sec)`. Change one thing at a time.

1. **Stay in-process.** The same small function ran about 2,060 times a second in a new process, 4,700 in a fork, and 173,000 in one process.
2. **Cap the input length.** Try `-max_len=256`. Most bugs have a small input that shows them, and short inputs run faster. Raise the cap if the smallest useful input is longer, as with a format that has a large header.
3. **Do setup once**, outside the function that the fuzzer calls. Load schemas and maps, compile patterns, and build tables there. Set thread pools to one thread.
4. **Remove output.** Silence logs. `-close_fd_mask=3` closes stdout and stderr in libFuzzer, but it also hides sanitiser reports, so replay crashes without it.
5. **Skip work that the check does not need**, such as rendering, or parsing the same input again.
6. **Instrument your own code only** (see [coverage.md](coverage.md)).
7. **Record less for each allocation.** `ASAN_OPTIONS=malloc_context_size=0` cut the time per input by 18% on one C++ project. Replay a crash without it, to see where the memory was allocated.
8. **Keep sanitisers on one worker** if they cost too much, and share its corpus with faster workers that have none.

If the rate falls to zero during a run, the target is stuck. Stop it and check for a hang or a leak.
