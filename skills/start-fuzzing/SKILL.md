---
name: start-fuzzing
description: Start fuzzing a project, or improve fuzzing it already has. Surveys the code, ranks the subsystems where fuzzing pays most, builds one in-process fuzz target, proves that it can find a bug, runs it within memory and time limits, and triages the crashes. Covers C, C++, Rust, Go, Python, JavaScript, and TypeScript, with general guidance for other languages. Use when someone asks to fuzz their code, add a fuzz target or harness, find bugs by fuzzing, choose what to fuzz first, speed up a fuzzer, raise its coverage, or work out whether a fuzzer crash is a real bug.
---

# Start fuzzing

Take a project to a fuzz target that works, or add the next one to a project that has some. One target that finds bugs is worth more than five that nobody has checked, so do not start a second until the first passes step 5.

## Safety rules

These hold in every step, and the user's deadline does not relax them.

1. **Read the target's whole call path before you run it.** The fuzzer will reach every branch, including the one that deletes files. Do not fuzz code that can reach the network, credentials, a database, a shell, or files outside a temporary folder. Stub that part, or choose another part.
2. **Cap every run** in time, memory, and workers. Start with one worker, 60 seconds, and 1 GB. Check free memory before you add workers, because the limits are per worker. [limits.md](references/limits.md) has the settings.
3. **Fuzz only code on this machine that the user may test.** Never send generated inputs to a live service.
4. **Keep a memory-safety crash private.** It may be exploitable. Tell the user, and do not put it in a public issue, a commit message, a CI log, or `PROGRESS.md` until they decide.
5. **Never weaken a check to make a crash go away.** Remove a check only when you can show that it is wrong, and say so. To get past a bug you have already reported, skip its inputs as [triage.md](references/triage.md) describes.
6. **Leave the project's own code alone** until the user agrees to the change, whether it is a fix or an assertion. Commit nothing, and open no issue or pull request, unless they ask. Put new files in the project's usual place for fuzz targets or tests, or in a new `fuzz/` folder if it has neither.

## How much to do

Build one target unless the user asks for more. They may give a number of targets, the name of a part, or "all", which means every subsystem that scores above 2. Each target takes several minutes, so for more than three, say how many you plan to build and wait for a yes, unless they have told you to go ahead.

If the project has fuzz targets or a `PROGRESS.md` already, this run should cover new ground: read [returning.md](references/returning.md) after the survey. To build more than one target, read [several.md](references/several.md).

## Scripts

The `scripts/` and `templates/` folders in this skill's folder do the mechanical work, so that every run does it the same way and prints only a few lines. Each one stops with an error when its input is not what it expects. If one fails or does not fit the project, read the error, then do that part by hand as the references describe.

| Script | Steps | What it does |
| --- | --- | --- |
| `scripts/survey.sh [DIR]` | 1, 2 | Lists languages, build files, and existing fuzzing, with lines and fix commits for each folder |
| `scripts/check-dict.pl FILE` | 4 | Checks a dictionary's syntax, and counts its tokens |
| `scripts/in-copy.sh [-p PATCH] -- COMMAND` | 5, 8 | Runs a command in a temporary copy of the project, with the patch applied only there. Then deletes the copy, and prints `git status` |
| `scripts/summarise.pl LOG` | 5, 6, 9 | Gives inputs, speed, coverage, the result, and the failing input, from a libFuzzer or Go log |
| `scripts/workers.sh [MB]` | 6 | Gives the number of workers that fit, and how to cap the whole run |
| `templates/` | 4 | `fuzz/run.sh` and `fuzz/replay.sh` for each engine |

## Steps

### 1. Survey

Find the languages, the build system, how the tests run, and any fuzzing that exists already (`fuzz/`, `LLVMFuzzerTestOneInput`, `func Fuzz`, `fuzz_target!`, `atheris`, `jazzer`, `proptest`, `hypothesis`, `fast-check`). If there is some, note which parts it covers and what it checks there, and whether it still builds. Look for a `PROGRESS.md` from an earlier run.

Start with `scripts/survey.sh`. Then read only what you need, because everything you read stays in the context for the rest of the run. Find things with `git ls-files`, `wc -l`, and `grep -n`, then read a function by its line range. Never print a build file or a source file of more than about 200 lines whole, and cut long command output with `head` or `tail`. Read whole call paths only for the subsystem chosen in step 2.

Check that the build works and the tests pass before you add anything. If either fails, or there are no tests, say so in the report. Carry on with the parts that still build, and compile the target by hand if you must.

Then split the program into subsystems, and write down what each takes in, what it remembers, and what it promises. Read [structure.md](references/structure.md), which shows where to cut for each kind of project. The right target is usually one subsystem, because a whole program is slow, hard to run safely, and hard to check.

### 2. Rank the subsystems

List every subsystem with its size in lines, from the survey or `wc -l`, and not from memory. Each one must end up scored, or dropped with a reason. A part that nobody mentions is the easiest to miss.

Look at two groups. Code that takes outside input: parsers, decoders, serialisers, and text transforms. Code that computes: evaluators, physics, path finding, layout, schedulers, compression, dates and units, and hand-written data structures.

**First, drop what you cannot fuzz well.** Keep a subsystem only if both hold:

- It builds here, and can be called in-process without the network, a clock, or a shell.
- You can write its check in one sentence, and quote the comment, document, or test that promises it. "It never crashes" is enough only for code with memory errors, or for code that takes outside input.

**Then score all that remain** from 0 to 2 on each question, and give the evidence for every score:

| Question | 0 | 2 |
| --- | --- | --- |
| **Untested:** how much of its promise does nobody check on unusual input? | A fuzz target or property test already checks it | Only a few examples, or none |
| **Complexity:** how easy is it to get wrong? | Short, straight-line code | Long functions with nested branches, recursion, or state that must stay consistent. Count lines and branches |
| **Impact:** what does a wrong answer do? | Someone sees it at once | It is a security hole, loses data, or spreads unseen through the rest of the program |

Add the scores. Break a tie in favour of the one with more past fixes (`git log --oneline -i --grep=fix -- <path>`), then the one that is easier to call. If the two groups both have a candidate, show at least one of each.

Search the existing tests for each subsystem's functions before you score Untested, and say which promises they miss.

Show the user the table with a file path, the evidence, the check in one sentence, and what you dropped and why. Show the best six if there are more, and name the rest. Recommend one, which may be a better version of an existing target. Then **stop and ask which to build**, unless they have already named a part or told you to go ahead.

### 3. Choose the check

Decide what "wrong" means before you write the harness. Take it from the documentation, the comments, and the tests, because a check stricter than the code's promise only produces false alarms. Take the strongest check that is cheap for this part. [checks.md](references/checks.md) explains each.

1. It does not crash, hang, or run out of memory.
2. A round trip gives back the input: `decode(encode(x)) == x`.
3. It agrees with another implementation: an older version, a slow and obvious one, or a library.
4. Its contract holds: assertions on entry and exit that say what the function promises. Write them in the harness, around the call. Step 8 proposes others for the project's own code.

The first alone misses wrong answers. A language without memory errors needs at least one of the others. A check that compares only outputs with each other, such as running the code twice, accepts an output that is wrong both times. Add one that compares the output with the input.

### 4. Build one target

Read only the reference for the language:

- C: [c.md](references/c.md)
- C++: [cpp.md](references/cpp.md), which builds on `c.md`
- Rust: [rust.md](references/rust.md)
- Go: [go.md](references/go.md)
- Python: [python.md](references/python.md)
- JavaScript and TypeScript: [javascript.md](references/javascript.md)
- Others: [other.md](references/other.md)

Every target gets two scripts in `fuzz/`, so that the user, a CI job, and the next run all run it the same way:

- `fuzz/run.sh [SECONDS]` builds the target from the current source, then fuzzes for that long, 60 by default. It saves each failing input in `fuzz/crashes/` and the whole log in `fuzz/logs/run.log`, and prints a few lines. It exits with 0 if nothing failed, 1 if an input failed, and 2 if the build or the fuzzer failed.
- `fuzz/replay.sh FILE` builds the target, then runs one input with every check on. It exits with 0 only if the input passes.
- Both read these settings from the environment: `FUZZ_SKIP` ([triage.md](references/triage.md)), `FUZZ_EMPTY=1` to start from nothing, `FUZZ_WORKERS`, `FUZZ_RSS_MB`, `FUZZ_TIMEOUT`, and `FUZZ_MAX_LEN`.

Copy `templates/<engine>/run.sh` and `templates/replay.sh`, and change only the lines marked `EDIT`. There are templates for `libfuzzer` (C and C++), `cargo-fuzz`, `go`, `atheris`, and `jazzerjs`. They expect seeds in `fuzz/seeds/<name>/` and a dictionary in `fuzz/<name>.dict`. For another tool, or a build that the template cannot express, write `run.sh` by hand to the same interface. If the project has a run script already, keep it, and add what the interface lacks.

In every language:

- Call the function in-process. Starting a program for each input is tens to hundreds of times slower.
- Build valid inputs when the function has a precondition, or reject the invalid ones before the call. A crash from an input that no caller could send is a false alarm.
- Let expected errors pass. Catch the exact error type the function documents, never every exception.
- Make it deterministic. Fix random seeds, and reset any state that one input can leave for the next.
- If it reads text or a file format, seed the corpus from the project's own tests, examples, and fixtures. Skip any that hold secrets or personal data. Also build it a dictionary of the tokens that the code looks for, as [dictionary.md](references/dictionary.md) describes, and check it with `scripts/check-dict.pl`. This is often the difference between finding nothing and finding a bug in seconds.
- If it builds structured values from the bytes, neither of those applies. Start from an empty corpus.
- Look for fixed limits in the source, such as a buffer's size or a maximum depth. Random changes rarely reach one, so add a seed at each limit and one past it, and check that the cap on input size lets them through.

### 5. Prove that it works

A fuzzer that finds nothing looks the same as one that is broken. Before you believe a clean run:

1. **Plant a bug.** Write it as a patch in a temporary folder outside the project, then run `FUZZ_EMPTY=1 scripts/in-copy.sh -p bug.patch -- fuzz/run.sh 60`. The patch goes only into a copy, because a session that stops early would leave it in the user's code. The bug must break the code in a way that the check should catch, in a branch that no seed reaches. An empty or one-byte input must not trigger it, since any target would find that. `FUZZ_EMPTY=1` starts from an **empty corpus**, because a saved one can make a weak target look quick. If it does not report the bug within a minute, find out why. First check that the copy runs its own code: a Python package installed in editable mode, or a configured CMake build folder, points back at the original. The input may never reach the bug, so look at [coverage.md](references/coverage.md) for a dictionary, a wrapper, or structured input. Or the check may not see it. Fix the target in the project, copy it across, and try again. If the target finds the bug only with its seeds, say so in the report, because it then depends on them. If a real crash comes first, keep it for step 7, get past it as [triage.md](references/triage.md) describes, and carry on until the planted one appears.
2. **Check the project.** `in-copy.sh` deletes the copy and prints `git status`. Your own files must be the only new changes.
3. **Look at the numbers** that `scripts/summarise.pl fuzz/logs/in-copy.log` prints. Inputs per second must stay above zero, and coverage must rise above its starting value. Coverage that stops after a few inputs means that the fuzzer is stuck at an early check.

### 6. Run it

Run `fuzz/run.sh 60`, then read the result with `scripts/summarise.pl fuzz/logs/run.log`, and fix the weakest part:

- Slow, under about 1,000 inputs a second for a small function: see [speed.md](references/speed.md).
- Coverage flat: see [coverage.md](references/coverage.md).
- Fast, with good coverage and no findings: strengthen the check, then run for longer.

Before you add workers, run `scripts/workers.sh`, and use at most the number that it gives.

Then read about 20 of the inputs in the corpus, and see what the code did with each. It may accept something that it should refuse, or refuse something valid, and no check reports that.

### 7. Triage each crash

Follow [triage.md](references/triage.md). In short: replay it, minimise it, then find out whether a real caller can send that input, and whether the project's documentation already describes the behaviour. Report it as one of:

- **Confirmed bug**, with the caller that can reach it.
- **Known limit**, with the place in the documentation that describes it.
- **Harness error**, which you then fix.
- **Unconfirmed**, with what you could not settle.

Never report an unconfirmed crash as a bug.

### 8. Find assertions for the project's own code

The harness sees only the function it calls. An assertion on a function deeper inside catches a wrong value where it first appears, and goes on working in the project's tests. Follow [assertions.md](references/assertions.md): list every function that the target ran, ask what each needs on entry and promises on exit, try the assertions in a temporary copy, and record them in `PROGRESS.md`. The project's own source does not change in this step.

### 9. Report, and propose what comes next

Write down what was covered, what was left, and any open findings in `PROGRESS.md` beside the targets. Read [progress.md](references/progress.md) first, and use its form. The next run starts from it.

Then tell the user, briefly:

- the subsystem, the check, and the planted bug that proved the target
- inputs run, inputs per second, and coverage, from `summarise.pl`, and the command to run it again, which is `fuzz/run.sh`
- each finding, with its minimised input, its class from step 7, and how long the fuzzer took to reach it. Say so if you found it by reading the code instead. Replay every input exactly as you print it, because one shortened by hand may no longer fail
- what the target does **not** check

Then show the assertions from step 8, in a table grouped by function. Give each one's place, its code, and the promise that it rests on, and say which functions have none. Ask which to add: all, some, or none. Add only those that the user accepts. With nobody there to answer, list them in the report and add none.

Then offer, and wait for an answer before doing any of them: fix the bugs and keep each input as a regression test, turn the minimised corpus into an ordinary test suite, run for longer, add a nightly job, or build the next target, which you name.
