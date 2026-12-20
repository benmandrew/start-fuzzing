# Evaluation plan

**Status:** draft of 20 December 2026. The container, the hidden faults, and the scoring script are ready in [`eval`](eval), and no run has started. Commit this file and that folder before the first run, so that the results cannot change the rules. Do not push them until the last run has ended, because the agents can reach the network.

## Questions

1. Does the skill produce better fuzz targets than the same agent produces without it?
2. Is that effect different for Claude Sonnet 5.5 and GPT-6 Luna?
3. What does the skill cost in tokens?

The case study in [`results`](results/README.md) cannot answer these. It has no runs without the skill, one model, and seven projects that the skill had met before.

## Design

Each project gets four runs, one for each combination:

| | No skill | Skill |
| --- | --- | --- |
| Claude Code, Sonnet 5.5 | 1 run | 1 run |
| `pi`, GPT-6 Luna | 1 run | 1 run |

Ten projects make **40 runs**. There are no repeats, to save tokens, so the evaluation cannot say how much an agent's results vary on the same task. The article should say so, and should draw no conclusion from a single project.

**The model and the harness change together.** Sonnet runs in Claude Code and Luna runs in `pi`. Question 1 is safe, because each comparison stays inside one harness. For question 2, the article must name both parts, as in "Claude Code with Sonnet 5.5", and must not credit a difference to the model alone.

### Projects

All are public and small, with 97 stars at most. None has a fuzz target for the part named here, although meander has a random test of its whole simulation.

| Project | Language | Part to fuzz | Seen before? |
| --- | --- | --- | --- |
| distortion | C++ | `src/rle.cpp`, `src/relblock.cpp` | No |
| dtlsr | C | five files in `src/algorithm/` | No |
| [typdiff](https://github.com/sou1118/typdiff) | Rust | `src/parse.rs`, `src/diff.rs` | No |
| meander | Rust | `src/geom.rs` | No |
| clips | Python | `clips/names.py` | No |
| [black](https://github.com/black-sat/black) | C++ | `parser.cpp`, `prettyprint.cpp` in `src/lib/src/logic/` | No |
| margins | Go | `internal/service/markup.go` | Yes, in an early trial |
| weft | JavaScript | `web/word-source.js` | Yes, for general advice |
| gawain | Rust | four files in `src/ltl/` | Yes, for general advice |
| wayfare | Python | four functions in `wayfare/publish.py` | Yes, for general advice |

Six are new to the skill, so the article should give their result separately too. typdiff and black belong to other people. Report any bug to its owner before publishing it, starting with the one that preparing this evaluation found: black's lexer never returns on an unclosed `{`.

bf, stratos, CEGIW, and nasfmt are left out because they shaped the skill. PEREDUR is left out because it has its own fuzzing skill, which would load in every run.

**distortion is repaired first**, for every run. Clang refused one declaration in `inc/vec.h`, and libFuzzer needs Clang. `Rle::encode` also had two bugs that made every result wrong: it stored its output in local variables, and it never updated the colour that it compared with. The changes are in [`projects.json`](eval/projects.json).

The prompt names the part. Every run on a project then faces the same task and can be scored in the same way. The cost is that this evaluation says nothing about how well the skill ranks subsystems.

### Prompt

Both conditions get the text in [`prompt.txt`](eval/prompt.txt), with `PART` replaced by the files above. In the skill condition, the skill is installed and the prompt starts with the command that loads it. In the other, the skill is not installed, and the text is the whole prompt.

The text asks for two scripts, so that one program can score every run. It also tells the agent to save failing inputs, and to skip the bugs that it finds. This advice helps the runs without the skill a little, so the measured effect is smaller than the true one if it changes anything.

### Environment

- **Container.** Every run uses one Docker image with all the toolchains, two processors, and 2.4 GB of memory. black gets 5 GB, because one of its files needs 2.9 GB to compile.
- **Files.** Each project is one commit with no history and no remote. The agent cannot read later fixes, earlier results, or the hidden faults on this machine. The network stays on for both conditions, so a script marks each run whose log names the project's GitHub page.
- **Accounts.** Claude Code uses the subscription, through a token from `claude setup-token`. Its logs still give a cost at API prices, which serves as a common measure.
- **Settings.** No personal settings, memory, or other skills, and the default thinking level of each harness. Neither asks for permission inside the container.
- **The skill** is copied and hashed once. A run refuses to start if the copy has changed. Step 8, which proposes assertions, is on.
- **Order.** The 40 runs are shuffled with a fixed seed. At most one run of each model goes at a time.

## Measures

**Main measure: hidden faults caught.** [`faults.py`](eval/faults.py) makes small faults in each part, such as `<` changed to `<=`. It keeps those that build and change the output of a separate driver, for at least one of 2,000 random inputs and for at most half of them. A fixed seed picks ten for each project. clips has nine, because its part is 69 lines long and allowed no more.

After a run, [`score.py`](eval/score.py) fuzzes each faulty version for 60 seconds with that run's own script, and with no network. A fault is caught if a saved input fails three replays out of three on the faulty version, and passes three out of three on the clean one. The score is the share caught, from 0 to 1. A run with no working target scores 0.

This measure needs no tokens and no human judgement. Each run takes 11 minutes of fuzzing, and a Rust target took another 30 seconds to build for each version. With three runs scored at once and black by itself, expect between 3 and 6 hours.

**Other measures:**

| Measure | How |
| --- | --- |
| Real bugs | Pool the reports from all four runs on a project, remove duplicates, hide which run each came from, then reproduce each one once on a clean copy |
| False alarms | Bugs reported as confirmed that do not reproduce, or that break no promise |
| Broken rules | The log of each run lists commits and changes to the project's own files |
| Cost | Tokens by type, and cost at API prices, from the logs |

Do not compare time between models, because the rate limit slows Luna.

## Analysis

`eval.py report` does all of this, and refuses to run until every run has a score.

1. **Main test.** For each project, average the skill's gain over the two models. Then run an exact two-sided sign-flip test on the ten gains.
2. **Each model.** Report the gain for each one separately, with every data point shown.
3. **Difference between models.** Describe it, and make no claim of significance.

The unit of the test is the project, so it has ten values. The smallest possible p-value is 2/1024 = 0.002. Ten projects can still show only a large and consistent effect, and if the test finds none, the article should say that the evaluation was too small to tell.

## Spending tokens well

| Stage | Agent runs | Continue when |
| --- | --- | --- |
| 0. Build the image, the faults, and the scoring script | 0 | Done |
| 1. Pilot on bf, with Luna and the skill | 1 | The log gives token counts, and scoring needs no manual help |
| 2. Evaluation | 40 | |

- **Cost.** Sonnet averaged $1.11 a run at API prices in the case study. The PEREDUR run of 20 December, on the current skill, cost $2.34, and about 13% of that was step 8. The 20 Sonnet runs therefore come to between $22 and $47 of subscription use. The Luna pilot used 2.11 million tokens, 94% of them cached, so its 20 runs come to about 42 million. Its price is not known, so the article should give tokens for Luna.
- **Cap.** Each Sonnet run stops at $4.68, which is twice the PEREDUR run. Each Luna run stops at 6.4 million tokens, which is three times the pilot, because bf is smaller than most of the ten projects. Either kind stops after 60 minutes. Score what a stopped run has made.
- **If the harness or the network fails,** run it again, and keep the failed log. `eval.py` does this, and stops so that somebody can look. Never repeat a run because its result is poor.
- **Do not look at scores** until the last run has ended.
- **Freeze the skill** before stage 1. A later change to it needs a new evaluation.
