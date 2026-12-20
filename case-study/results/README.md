# Results

A frozen version of the skill, kept in [`../skill`](../skill) (SHA-256 starts `72f0b0f1ae92`), ran once on each of seven projects, on 19 December 2026, in Claude Code with Claude Sonnet 5.5. `../run-all.sh` started the runs, three at a time, on an eight-core Mac. The first began at 19:21:52 and the last ended at 19:50:10, which is 28 minutes. Claude Code put the total cost at $7.79. The other files here are the reports as the agent wrote them, except that `bf.md` is shortened in three places.

| Project | Part fuzzed | Seconds | Cost | First found by the fuzzer | First found by reading | First fuzzer failure after |
| --- | --- | --- | --- | --- | --- | --- |
| [nasfmt](nasfmt.md) (Rust) | Parser and formatter | 954 | $1.41 | 6 bugs | 8 bugs | 109 s |
| [CEGIW](CEGIW.md) (Python) | Interval weakening | 381 | $1.07 | 5 bugs | 2 bugs | 88 s |
| [stratos](stratos.md) (Rust) | Save loading | 1,049 | $1.85 | 5 bugs | 0 | 220 s |
| [bf](bf.md) (C) | Optimiser | 430 | $0.90 | 0 | 3 bugs | |
| [wayfare](wayfare.md) (Python) | Merging of road segments | 456 | $0.79 | 1 unconfirmed | 0 | |
| [gawain](gawain.md) (Rust) | Formula evaluators | 649 | $0.75 | 0 | 1 limit that the project documents | |
| [weft](weft.md) (JavaScript, Python) | Word lists in the browser | 542 | $1.02 | 0 | 1 suspicion, not tested | |

**These counts differ from the agents' reports.** A bug counts as found by reading if the session log shows the agent trying it by hand before the fuzzer reported it. That moves four bugs which the reports credit to the fuzzer: both in bf, and `near_f` and `7//2` in nasfmt. The fuzzer did find all four again once it had a target, along with the unbounded `U` in CEGIW.

## How they were checked

Each bug was reproduced again on a clean clone, away from the agent's own target.

| Project | Judge | Result |
| --- | --- | --- |
| nasfmt | NASM 3.02 for the 9 that change or break the program. For 3 of the layout bugs, the output of one pass against two. For `struc rest` and the panic, the output itself | All 14 reproduced. Two need `--upper` |
| CEGIW | A second evaluator, written from the definitions (`../replay/intervals.py`), for 6. A direct call for `choose_weakest_interval` | All 7 reproduced |
| stratos | A loader written for this check. The map-edge bug also reproduces through the public API alone | All 5 reproduced. One panics only in a build with overflow checks |
| bf | The interpreter, built from a clean clone | All 3 reproduced |
| wayfare | A direct call to `coalesce` | The function keeps both lines. Nobody has checked whether real roads ever contain such a loop |
| gawain, weft | None needed | |

`../replay.sh WORKDIR` repeats the main ones in about 20 seconds.

## Read these with care

- **All seven projects had been used in earlier trials.** Those trials had already found some of these bugs, such as `[-<+>]` in bf. No run could read their results. bf, stratos, and CEGIW shaped the skill while it was being written. The other four gave it only general advice. One piece, to compare the output with the input, came from a trial of nasfmt with another model. The three earlier runs on nasfmt with Claude had done that without being told.
- **One CEGIW bug was already known.** `!p R[1,2] (p R[0,0] p)`, where the lower bound is added twice, had been fixed on 23 August 2026 in a commit that had not yet been pushed. The run saw only the public code, and found it again.
- **The skill has changed since these runs.** The main change is a step that proposes assertions for the project's own code. `SKILL=.. ./run.sh NAME WORKDIR`, from this repository's `case-study` folder, tries the current version.
- **PEREDUR has no result here yet.** It is the only C++ project, and was added to `../projects.txt` after these runs.
- **This is one run each.** A model's runs differ. Earlier trials on wayfare chose other parts and found other bugs.
- **bf and stratos already had fuzz tests**, which pass at these commits.
- **Four of the six nasfmt bugs that the fuzzer found first only affect layout.** Its agent calls one of them, `struc rest`, contrived. The other two, `MyLoop:` and `push[V]`, come from the same step, which puts the first word of a line in lower case.
- **Four of the five stratos bugs need a save file that somebody has edited on purpose.** The fifth needs a map with a deposit at its edge and an extractor built on it, which the game's own map generator never makes.
- **One bf bug is open to argument.** `<>` leaves the tape and comes back, and the optimiser removes it. The interpreter's header says that leaving the tape is an error, but another document calls it undefined.
