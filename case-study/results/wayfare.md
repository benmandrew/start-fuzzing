I built a fuzz target for the road-merging code in `wayfare/publish.py` (`coalesce` and `merge_overview`). It found one issue, which I've classed as unconfirmed. I changed no project code; everything new is in `fuzz/`, uncommitted.

**The check.** Within each group of identical attributes, the output must keep every road segment of the input and invent none. Lines must be merged as far as they can be, never through a junction, and row order must not change the result.

**Proof that it works.** I planted two bugs in a temporary copy, each run starting from an empty corpus:

| Planted bug | Caught as |
| --- | --- |
| Extending a line backwards forgets to reverse the added piece | `segments lost or invented` |
| The overview merge ignores differences in service count above 2 | `merge_overview: weights changed` |

Both were caught in the first few seconds, and both crashing inputs pass on the real code.

**Results.**
- **Main run:** 117,328 inputs in 61 s (about 1,900 a second), with coverage rising from 85 to 109 edges. It had the one finding skipped and found nothing else.
- **Final check:** another 39,068 inputs after a lint-only edit, also clean. `ruff check` and the format check pass.

### Finding: a two-way loop is drawn twice (unconfirmed)

An edge that starts and ends at the same point, plus its reverse with the same services, comes out as two lines on top of each other. The code says it drops one of each such pair. I replayed this:

```python
from wayfare import publish
A, B, C = (0, 0), (10, 0), (10, 10)
row = lambda i, pts: (i, 1, None, [p[0] for p in pts], [p[1] for p in pts], 1, ["42"], 1)
publish.coalesce([row(1, [A, B, C, A]), row(2, [A, C, B, A])])  # returns 2 features, expected 1
```

- **Cause:** `_dedupe_reversed` picks a direction by comparing the first and last points. On a loop they are equal, so the reverse is never matched.
- **Time to find:** about 17,000 inputs, a few seconds.
- **Why unconfirmed:** I don't know whether Valhalla ever returns a single edge that closes on itself; it may split loops. A query on a built database for edges whose first and last points match would settle it.
- **Effect if real:** some extra tile weight. The second line sits exactly under the first, so the map should look the same.

The input is saved as `fuzz/findings/loop-twin`. My first version of the skip for it was wrong and missed pairs arriving in the other order; I fixed it and reran both planted bugs and the main run.

### Run it again

From the repository root, inside `nix develop` (`fuzz/.venv` already exists):

```sh
mkdir -p fuzz/corpus fuzz/crashes
WAYFARE_FUZZ_SKIP_LOOP_TWINS=1 fuzz/.venv/bin/python fuzz/fuzz_coalesce.py -max_total_time=60 \
    -rss_limit_mb=1024 -timeout=5 -max_len=256 -artifact_prefix=fuzz/crashes/ fuzz/corpus/
```

Leave off the variable to hit the loop finding again.

### What it does not check
- The database query, row ordering and chunking in `export_edges_geojsonl`.
- More than 10 edges or 6 distinct points at once.
- Repeated consecutive points, or an empty road name next to a missing one.
- The service-list cap at its real value of 64; the target lowers it to 3.

The ranking and these gaps are recorded in `fuzz/PROGRESS.md`.

**Next, if you want it:** I'd build a second target for the route chaining and cutting in `osm.py` and `trace.py`, which tied for the top score. I could instead fix the loop case and keep its input as a regression test, run this one for longer, or add a nightly job.
