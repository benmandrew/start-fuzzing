I found no disagreement: in the final 60-second run, the browser's word derivation matched `lexicon.members` on every input. I fixed no code; the only change is a new `fuzz/` folder, uncommitted.

**Target:** `web/word-source.js`, together with the table from `tools/export_table.py`. It scored highest because `check_words.mjs` only compares the 37 category roots under the shipped settings, and a wrong list for any other node would look plausible.

**Check:** each input builds a small synthetic WordNet and picks selection settings. The real Python exporter writes a table from it, and `WordTable` must return the same words, order and Zipf values as the real `lexicon.members`.

**Proof it can find a bug:** in a temporary copy, I made `min_depth` above 1 ignore a synset's second hypernym. Starting from an empty corpus, it was caught in about 1–2 seconds (9,535 inputs), with `word-source.js` giving `["ant","ox"]` where Python gave `[]`.

**Final run**

| Measure | Result |
| --- | --- |
| Inputs | 240,145 in 61 s, each with 1–3 queries |
| Speed | about 3,900 inputs a second |
| Coverage | 123 edges in the `web/` code |
| Findings | none |

One earlier crash was an error in my harness, not in your code: a fuzzer timer interrupted a pipe read (`EINTR`), and it now retries.

To run it again:

```sh
nix develop --command fuzz/run.sh 60
```

The first run on a fresh checkout downloads Jazzer.js 4.0.0 from npm into `fuzz/.work/`, which git ignores.

**What it does not check**
- **Real WordNet:** the graphs have at most 10 synsets and 11 distinct words, so real sense ordering and plural handling (morphy) are only imitated.
- **Many empty answers:** in a sample of random inputs, only about 30% of queries returned any words, and 8% returned three or more. A generator that favours non-empty lists would test more.
- **Settings limits:** `target` stops at 7, and `max_rank` and `min_depth` at 3.
- **Other paths:** fetching and caching the table, hand-added `EXTRA_WORDS`, and the on-disk word cache are not covered.

`fuzz/PROGRESS.md` records this, along with the ranking of the other parts.

I can run this target for longer, add a nightly job, or turn its corpus into an ordinary test. The next target I'd build is settings loading in `src/weft/config.py`: any file should either load or raise `ConfigError`. From reading the code, I suspect a config file that isn't valid UTF-8 escapes as a `UnicodeDecodeError` instead. I haven't run that to confirm it.
