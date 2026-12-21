## Evaluating the skill

I wanted to know whether the skill makes an agent write better fuzz targets than the same agent writes without it. So I ran 40 agent sessions, half with the skill and half without, and scored every *fuzz target* on faults that no agent could see.

### Design

Ten small public projects took part, written in C, C++, Rust, Python, Go, and JavaScript, and none of them has more than 97 stars. Each prompt named the part to fuzz, such as `src/geom.rs` in meander or the parser and printer of [black](https://github.com/black-sat/black), so that every run on a project faced the same task. Six projects were new to the skill. The other four had come up while I was writing it: margins in an early trial, and weft, gawain, and wayfare as sources of general advice.

Each project got four runs, one with the skill and one without for each of two agents, Claude Code with Sonnet 5.5 and `pi` with GPT-6 Luna. The model and the *agent harness*, the program that drives the model, change together, so I credit no difference between the two agents to the model alone. Both conditions got the same prompt, which asked for two scripts so that one program could score every run. It also told the agent to save failing inputs and to skip the bugs that it found, which helps the runs without the skill a little, so the measured effect is if anything smaller than the true one.

Every run used one Docker image with all the toolchains, two processors, and 2.4 GB of memory, except black, which got 5 GB because one of its files needs 2.9 GB to compile. Each project was a single commit with no history and no remote, so an agent could not read later fixes or the hidden faults. The skill was frozen at tag `eval-2026-12` and hashed, and a run refused to start if its copy had changed. The 40 runs went in an order shuffled with a fixed seed, and each one stopped at 60 minutes, at $4.68 at application programming interface (API) prices for Sonnet, or at 6.4 million tokens for Luna.

### Scoring

The main measure is a form of *mutation testing*. A script made small *faults* in each part, such as a `<` changed to `<=`, and kept those that built and that changed the output of a separate driver for at least one of 2,000 random inputs and at most half of them. A fixed seed then picked ten for each project, except clips, which got nine because its part is 69 lines long and allowed no more.

After each run, a scoring script fuzzed every faulty version for 60 seconds with that run's own script and with no network. A fault counted as caught if a saved input failed three replays out of three on the faulty version and passed three out of three on the clean one. A run's score is the share of faults caught, from 0 to 1, and a run with no working target scores 0. Nobody judged anything by hand, and scoring spent no tokens.

The *gain* on a project is the score with the skill minus the score without it, averaged over the two agents. An exact two-sided *sign-flip test* on the ten gains then gives a *p-value*, the chance of gains this lopsided if the skill made no difference. With ten projects the smallest possible p-value is 2/1024, or 0.002, so only a large and consistent effect can show up at all.

### Results

The mean gain over the ten projects was +0.232, and the sign-flip test gave p = 0.0156. With the skill, the score rose in 13 of the 20 pairs of runs, stayed the same in 4, and fell in 3. The mean gain was +0.196 for Claude Code with Sonnet 5.5 and +0.269 for `pi` with GPT-6 Luna, and with one run per cell I make no claim about that difference.

| Project | New to the skill | Claude Code without | Claude Code with | `pi` without | `pi` with | Gain |
| --- | --- | --- | --- | --- | --- | --- |
| distortion | yes | 0.70 | 0.90 | 0.60 | 0.70 | +0.15 |
| dtlsr | yes | 0.50 | 1.00 | 0.10 | 0.50 | +0.45 |
| typdiff | yes | 0.40 | 0.50 | 0.10 | 0.60 | +0.30 |
| meander | yes | 0.60 | 1.00 | 0.20 | 0.70 | +0.45 |
| clips | yes | 0.11 | 0.67 | 0.44 | 0.33 | +0.22 |
| black | yes | 0.30 | 0.60 | 0.30 | 0.60 | +0.30 |
| margins | no | 0.10 | 0.10 | 0.20 | 0.10 | -0.05 |
| weft | no | 0.90 | 0.90 | 0.00 | 1.00 | +0.50 |
| gawain | no | 0.50 | 0.40 | 0.10 | 0.20 | +0.00 |
| wayfare | no | 0.60 | 0.60 | 0.60 | 0.60 | +0.00 |

The six projects that were new to the skill all gained, from +0.15 on distortion to +0.45 on dtlsr and meander, with a mean of +0.31. With the skill, 11 of their 12 runs beat the matching run without it. The exception was `pi` on clips, which fell from 0.44 to 0.33, one fault out of nine. The largest single rise was Claude Code on clips, from 0.11 to 0.67, and three more pairs rose by 0.50.

The four projects that the skill had met before gained a mean of +0.11. wayfare scored 0.60 in all four runs, and no run on margins scored above 0.20. weft's +0.50 comes from a single pair, because Claude Code scored 0.90 on it both ways. Without the skill, `pi` scored 0.00 on weft, because every input that it saved against a fault also failed on the clean code, so none counted; with the skill it caught all ten.

The skill costs tokens. Claude Code used a mean of 552,852 tokens a run without it and 936,102 with it, which is $0.28 against $0.40 at API prices. `pi` used 666,227 tokens without it and 3,364,753 with it, about five times as many. I did not know Luna's price, so I give its cost in tokens only.

No run made a commit. Seven runs changed a file in the project, and in each case that file was `.gitignore`.

### Bugs in other people's code

[typdiff](https://github.com/sou1118/typdiff) and black belong to other people, so any bug in them went to the owner before it went in this post. Preparing the evaluation turned up a hang in black's *lexer*, which never returned on an unclosed `{` and grew its memory until allocation failed. I reported it on 20 December 2026 as [issue 136](https://github.com/black-sat/black/issues/136), with a fix in [pull request 137](https://github.com/black-sat/black/pull/137). black's parser also dereferenced an empty token when a quantifier had no `.`, and its printer wrote reals such as `1e-05.0` that do not parse back. I reported those on 21 December as [issue 138](https://github.com/black-sat/black/issues/138) and [issue 139](https://github.com/black-sat/black/issues/139), with fixes in [pull request 140](https://github.com/black-sat/black/pull/140) and [pull request 141](https://github.com/black-sat/black/pull/141). None of the three fixes is merged yet.

An agent's own account of where a bug came from is not to be trusted. In an earlier case study, which ran the skill once on seven projects that it had already met, I counted a bug as found by reading if the session log showed the agent trying it by hand before the fuzzer reported it. The agents' reports credited the fuzzer with 20 bugs against 9 for reading, but the logs gave 16 against 13, plus one unconfirmed fuzzer finding on wayfare. Reading found 8 of the bugs in nasfmt and all 3 in bf, while the fuzzer found all 5 in stratos.

### Limits

Each of the 40 cells ran once, to save tokens, so the evaluation cannot say how much an agent's result varies on the same task, and I draw no conclusion from any single project. Ten projects can show only a large and consistent effect, and the table above is the whole of the data.

Each project was pinned at one commit, and distortion was repaired first for every run. Clang refused one declaration in `inc/vec.h`, and `Rle::encode` had two bugs that made every result wrong: it stored its output in local variables, and it never updated the colour that it compared with.

The prompt named the part to fuzz, so the evaluation says nothing about how well the skill ranks the subsystems of a project. The network stayed on for both conditions, and a script flagged every run whose log named the project's GitHub page. All eight runs on meander and typdiff were flagged. The faults existed only on the machine that ran the evaluation, so the page could not reveal them.

The scores and each run's record are in the repository's `case-study/eval/results` folder, and the session logs stay on the machine that ran them.

Forty runs showed that the skill helps an agent write targets that catch more planted faults. Whether those targets also find more real bugs is what the next evaluation has to count.
