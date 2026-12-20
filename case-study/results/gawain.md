I built one fuzz target, `evaluate`, and found no new bugs. Its 240-second run did 794,064 inputs with no failures, and I fixed nothing in the project.

**What it tests**

The target covers the formula evaluators, rewrites and printers: `src/ltl/{simplify,canonical,print}.rs`, `src/oracle/{lasso,packed}.rs` and the trace-file parser for valid input. It generates a formula and a finite word or a looping one (a "lasso"). It then compares the project's answers with a small reference evaluator that I wrote from the LTL definitions. A wrong answer here could let the search accept a repair that the traces violate, and nothing would crash.

**Proof that it works**

In a scratch copy, I made the packed evaluator's loop handling do one pass instead of two. Starting from an empty corpus, the target caught this after 56,881 inputs, about 3 seconds. The copy is deleted.

**Numbers**

- **Speed:** about 3,300 inputs per second on average over the long run, with one worker.
- **Coverage:** it rose from 527 to 1,660 edges.
- **Memory:** 40 MB at peak.

To run it again from the repository root:

```sh
cargo +nightly fuzz run -s none evaluate -- -max_total_time=240 -rss_limit_mb=1024 -timeout=5 -max_len=256
```

**Finding: one known limit**

On finite words, `simplify` changes the meaning of `X false`. For example, `X !true` on a one-position word with no atoms is true, but it simplifies to `false`.

- **Class:** known limit, described under "Two rewrites assume LTL" in `docs/dev/oracle.md`. I spotted it by reading the code, and with the skip removed the fuzzer reached it after 676 inputs, in under a second.
- **Effect:** according to that document, it only changes vacuity flags and which candidates the search proposes, because Spot still proves every reported weakening. I did not check that claim.
- **In the harness:** only the `simplify` comparison is skipped, and only for finite words containing this pattern.

**What it does not check**

- Formulas with more than 12 operators, words longer than 70 positions, or more than 4 atoms.
- Parsing of arbitrary or malformed text, either formulas or trace files.
- Caches reused across many formulas, or trace sets with several traces.
- Lassos as thoroughly as finite words: only about 1 in 5 saved inputs is a lasso.
- Anything that needs Spot, SPIN, nuXmv or TAPAAL. They aren't on `PATH` here, so the existing tests that need them skipped themselves; the rest passed.

**Ranking** (untested + complexity + impact, each 0–2)

| Subsystem | Score | Status |
| --- | --- | --- |
| Evaluators, rewrites and printers | 6 | fuzzed |
| `src/mcc.rs`, net and property XML parser | 5 | next |
| `src/rers.rs`, Promela model parser | 4 | not yet |
| `src/search/operators.rs`, mutation rules | 4 | not yet |
| `src/oracle/hoa.rs`, automaton reader | 4 | not yet, needs a small source change to reach it |
| `src/search/{nsga2,grade,demotion}.rs` | 3 | not yet |

The other subsystems, including those I dropped and why, are listed in `fuzz/PROGRESS.md`.

Everything new is in `fuzz/` and is uncommitted. I ran without a sanitizer (`-s none`) because the code under test is safe Rust. The `systemd-run` limits in your `CLAUDE.md` don't exist on macOS, so I relied on the fuzzer's own time and memory caps.

**Possible next steps**

- Build the next target, for `src/mcc.rs`: any input file should give a result or an error, never a panic.
- Fix the `X false` fold for finite words and keep the example as a regression test.
- Turn the saved inputs into an ordinary test, run this target for longer, or add a nightly job.

Which would you like, if any?
