I built a fuzz target for the IR optimiser (`optimise_program` in `src/ir.c`). It found two ways the optimiser changes what a valid program does, and while reading the code I found more problems. I fixed nothing.

*[This copy is shortened. Findings that are still being looked at were left out, here and in two other places.]*

## The target
`fuzz/fuzz_optimise.c` runs each program in the interpreter twice, unoptimised and optimised. It compares how the run ends, the output, the input consumed and, on normal completion, the tape and data pointer.

- **Proof it works:** in a temporary copy of the source, I made the optimiser drop the third target of a multiply loop. Starting from an empty corpus with the dictionary, the target caught it after about 145,000 inputs.
- **Main run:** 760,039 inputs in 60 s at about 12,500 per second, 232 edges covered, no new failures. A final 20 s run after my last edit was also clean. Both runs skip the two findings below.
- **Corpus check:** of 316 saved programs, 282 finished and were compared. The other 34 ran past the step limit.

To run it again, inside `nix develop`:
```sh
fuzz/build.sh
FUZZ_SKIP=zero-multiply,lost-oob MallocNanoZone=0 fuzz/out/fuzz_optimise \
  -max_total_time=60 -rss_limit_mb=1024 -timeout=5 -max_len=512 \
  -dict=fuzz/optimise.dict -artifact_prefix=fuzz/out/crashes/ fuzz/out/corpus
```
`fuzz/PROGRESS.md` also shows how to add the project's example programs as seeds.

## Optimiser findings (confirmed bugs)

| Program | Should | Does | Found by |
|---|---|---|---|
| `[-<+>]` | Skip the loop and exit 0 | `tape pointer out of bounds`, exit 1 | Fuzzer, under 1 s |
| `<>` | Fail as out of bounds | Exits 0 | Fuzzer, under 1 s |
| `+[--]` | Loop forever | Halts | Reading the code |

- **`[-<+>]`:** the multiply instruction checks its target cells even when the counter is 0. `[<+>-]` does the same through `bfi` and through `bfc`, including with `-U`, which still runs this optimiser.
- **`<>`:** cancelling the pair removes its bounds check. `interp.h` says leaving the tape returns -1. However, `docs/OPTIMISATION.md` calls out-of-range moves undefined behaviour, so you may consider this intended. That section also says `bfc` emits no bounds checks, which is out of date.
- **`+[--]`:** `[--]` and `[++]` are turned into "set to zero", which is wrong for odd cell values. The target can't catch this, because it skips programs that don't finish.

## Not checked
- The LLVM code generation and optimisation passes are never run by this target.
- It skips programs over 4,096 steps or over 512 bytes.
- It uses one fixed input sequence and never tests end of input.
- The `lost-oob` skip hides any other difference in out-of-bounds runs of programs where `<>` or `><` cancels.

## Setup notes
The existing tests pass in the Nix shell. Homebrew's LLVM 23 failed to configure (missing `ZLIB::ZLIB` target), and the expect tests only work when the build folder is `build/`. Everything new is in `fuzz/`, uncommitted, and I removed the build folders I created.

## Possible next steps
I can do any of these if you like:
- Fix the bugs and keep each input as a regression test.
- Run the target for longer, or add a nightly job.
- Turn the corpus into an ordinary test suite.
- Build the next target: **LLVM code generation**, checking that compiled programs behave like interpreted ones.
