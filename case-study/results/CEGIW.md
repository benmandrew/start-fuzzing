I built one fuzz target for the interval weakening code, and it found real bugs: the tool can return wrong intervals, or wrongly say no weakening exists. I fixed none of them, and `src/` is unchanged.

**Target:** `fuzz/fuzz_weaken.py` tests `weaken.py`, `ctx.py` and `marking.py` against a direct implementation of the MTL semantics. It checks that a returned interval makes the formula true on the trace and that no smaller change does. It also checks that "none" is returned only when nothing works.

**Proof it works:** I planted an off-by-one in `_weaken_direct_always` in a copy of the project. Starting from an empty corpus, the fuzzer caught it after 36,657 inputs, about a second.

**Clean run, with the six known bugs skipped:** 413,713 inputs in 61 s (about 6,800/s), 425 edges covered. In the saved corpus, 126 inputs got a new interval, 436 got "none" (checked against the semantics too) and 4 never reached `weaken`.

## Findings

All six reproduce through `python -m src.analyse_cex`, so I class them as confirmed bugs.

| `--mtl` | `--de-bruijn` | Tool says | Correct | Found after | Cause |
| --- | --- | --- | --- | --- | --- |
| `F[0,0] p & (q R[0,1] r)` | 0 | none | `[0,1]` | ~2,500 inputs | `R` is false if its left side never holds, even when the right side always does |
| `F[0,0] p & G[1,∞] r` | 0 | `[0,1]` | none | 3,844 inputs | unbounded `F`/`G` with a lower bound above 0 skips positions |
| `F[0,0] p & G (q U r)` | 0 | none | `[0,1]` | see below | unbounded `U` doesn't wrap round the loop |
| `X (F[0,0] p)` | 0 | `ValueError` | a result | 4,267 inputs | `split_formula` has no case for `X` |
| `!p R[1,2] (p R[0,0] p)` | 1 | `[0,0]` | none | 34,884 inputs | `_aux_release_right` adds the lower bound twice |
| `G[0,1] (r R[1,∞] !q)` | 0 | `[1,∞]` (unchanged) | `[1,1]` | 195,057 inputs | `_interval_abs_diff` ranks "no change" as the weakest when the bound is ∞ |

Each command needs its trace file; `sh fuzz/findings/replay.sh` runs all six. I found the unbounded `U` bug by reading the code, then confirmed that the fuzzer finds it too.

**A seventh, found by reading:** `choose_weakest_interval` treats an upper bound of 0 as ∞. Given `[0,0]` and `[0,3]` for a contraction, it picks `[0,3]`. I reproduced this by calling the function, not through the full model checker loop. The command is in `fuzz/PROGRESS.md`.

Any published or saved results that involve `R`, or unbounded operators, are worth re-checking once these are fixed.

## Not checked
- Finite traces with no loop.
- Traces over 6 states, interval bounds over 8, or integer and string variables.
- Speed with very large bounds.
- The model checker loop, the parser, the trace readers and `mtl_to_ltl`.

## Running it again
In an environment with `requirements.txt` and `fuzz/requirements.txt` installed:

```sh
mkdir -p fuzz/corpus
FUZZ_SKIP=marking-release,marking-until-wrap,marking-unbounded-start,next-context,release-right-offset,unbounded-target \
python3 fuzz/fuzz_weaken.py -max_total_time=60 -rss_limit_mb=1024 -timeout=5 \
    -max_len=256 -artifact_prefix=fuzz/ fuzz/corpus/
```

The 175 unit tests passed before I started. Separately, `tests/test_trace2marking.exp` prints "Program ended too early" but exits 0, so `make test` won't catch it.

## Next steps
I can do any of these:
- Fix the bugs, keeping each case as a regression test.
- Turn the corpus into ordinary tests, once the bugs are fixed.
- Run the fuzzer for longer or add a nightly job.
- Build the next target: `mtl_to_ltl`, checking that the LTL sent to the model checker means the same as your MTL.
