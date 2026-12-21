---
name: start-fuzzing
description: Start fuzzing a project, or improve fuzzing it already has. Surveys the code, ranks the subsystems where fuzzing pays most, builds one in-process fuzz target, proves that it can find a bug, runs it within memory and time limits, and triages the crashes. Covers C, C++, Rust, Go, Python, JavaScript, and TypeScript, with general guidance for other languages. Use when someone asks to fuzz their code, add a fuzz target or harness, find bugs by fuzzing, choose what to fuzz first, speed up a fuzzer, raise its coverage, or work out whether a fuzzer crash is a real bug.
---

# Start fuzzing

Take a project to a fuzz target that works, or add the next one to a project that has some. One target that finds bugs is worth more than five that nobody has checked, so do not start a second until the first passes step 5.

A fuzzer runs the code on many generated inputs, keeps those that reach new code, and reports any that crash. Everything below serves one of three aims: reach more code, run faster, or turn more wrong behaviour into a crash.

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

If the project has fuzz targets already, this run should cover new ground. Read [progress.md](references/progress.md) after the survey. It also covers building several targets in one run.

## Steps

### 1. Survey

Find the languages, the build system, how the tests run, and any fuzzing that exists already (`fuzz/`, `LLVMFuzzerTestOneInput`, `func Fuzz`, `fuzz_target!`, `atheris`, `jazzer`, `proptest`, `hypothesis`, `fast-check`). If there is some, note which parts it covers and what it checks there, and whether it still builds. Look for a `PROGRESS.md` from an earlier run.

Read only what you need, because everything you read stays in the context for the rest of the run. Find things with `git ls-files`, `wc -l`, and `grep -n`, then read a function by its line range. Never print a build file or a source file of more than about 200 lines whole, and cut long command output with `head` or `tail`. Read whole call paths only for the subsystem chosen in step 2.

Check that the build works and the tests pass before you add anything. If either fails, or there are no tests, say so in the report. Carry on with the parts that still build, and compile the target by hand if you must.

Then split the program into subsystems, and write down what each takes in, what it remembers, and what it promises. Read [structure.md](references/structure.md), which shows where to cut for each kind of project. The right target is usually one subsystem, because a whole program is slow, hard to run safely, and hard to check.

### 2. Rank the subsystems

List every subsystem with its size in lines, from a count of the source files and not from memory. Each one must end up scored, or dropped with a reason. A part that nobody mentions is the easiest to miss.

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

In every language:

- Call the function in-process. Starting a program for each input is tens to hundreds of times slower.
- Build valid inputs when the function has a precondition, or reject the invalid ones before the call. A crash from an input that no caller could send is a false alarm.
- Let expected errors pass. Catch the exact error type the function documents, never every exception.
- Make it deterministic. Fix random seeds, and reset any state that one input can leave for the next.
- If it reads text or a file format, seed the corpus from the project's own tests, examples, and fixtures. Skip any that hold secrets or personal data. Also build it a dictionary of the tokens that the code looks for, as [dictionary.md](references/dictionary.md) describes. This is often the difference between finding nothing and finding a bug in seconds.
- If it builds structured values from the bytes, neither of those applies. Start from an empty corpus.
- Look for fixed limits in the source, such as a buffer's size or a maximum depth. Random changes rarely reach one, so add a seed at each limit and one past it, and check that the cap on input size lets them through.

### 5. Prove that it works

A fuzzer that finds nothing looks the same as one that is broken. Before you believe a clean run:

1. **Plant a bug.** Copy the project to a temporary folder, and plant the bug only there, because a session that stops early would leave it in the user's code. Break the copy in a way that the check should catch, in a branch that no seed reaches. An empty or one-byte input must not trigger it, since any target would find that. Run the target on an **empty corpus**, because a saved one can make a weak target look quick. If it does not report the bug within a minute, find out why. The input may never reach the bug, so look at [coverage.md](references/coverage.md) for a dictionary, a wrapper, or structured input. Or the check may not see it. Fix the target in the project, copy it across, and try again. If the target finds the bug only with its seeds, say so in the report, because it then depends on them. If a real crash comes first, keep it for step 7, get past it as [triage.md](references/triage.md) describes, and carry on until the planted one appears.
2. **Delete the copy**, and confirm with `git status` that your own files are the only new changes in the project.
3. **Look at the numbers.** Inputs per second must stay above zero, and coverage must rise above its starting value. Coverage that stops after a few inputs means that the fuzzer is stuck at an early check.

### 6. Run it

Run for 60 seconds, then read the result and fix the weakest part:

- Slow, under about 1,000 inputs a second for a small function: see [speed.md](references/speed.md).
- Coverage flat: see [coverage.md](references/coverage.md).
- Fast, with good coverage and no findings: strengthen the check, then run for longer.

Then read about 20 of the inputs in the corpus, and see what the code did with each. It may accept something that it should refuse, or refuse something valid, and no check reports that.

### 7. Triage each crash

Follow [triage.md](references/triage.md). In short: replay it, minimise it, then find out whether a real caller can send that input, and whether the project's documentation already describes the behaviour. Report it as one of:

- **Confirmed bug**, with the caller that can reach it.
- **Known limit**, with the place in the documentation that describes it.
- **Harness error**, which you then fix.
- **Unconfirmed**, with what you could not settle.

Never report an unconfirmed crash as a bug.

### 8. Find assertions for the project's own code

The harness sees only the function it calls. An assertion on a function deeper inside catches a wrong value where it first appears, and goes on working in the project's tests. Read [checks.md](references/checks.md) now, because it says which assertions are worth having. Then:

1. **List every function that the target ran**, from the coverage report that [coverage.md](references/coverage.md#getting-the-report) shows how to make. Include private and `static` helpers and each pass of a longer process, which no harness calls directly.
2. **Ask two questions of each one:** what does it need on entry, and what does it promise on exit? Write an assertion for each answer that the types do not already guarantee. If a data structure has a rule, put it on entry and exit of every function that changes the structure, so that a failure names the one that broke it. Where a function has nothing worth checking, write "none" and go on to the next. There is no limit on how many you propose.
3. **Try them all in a temporary copy**, with the project's tests and then the target for 60 seconds. Drop any that are wrong, and any that a valid input could break even though the target never builds one. If one is right and fails, you have found a bug: report it, and offer the assertion together with the fix. The project's own source does not change in this step.
4. **Record them in `PROGRESS.md`**, with one row for each assertion and one line that names the functions with none.

### 9. Report, and propose what comes next

Write down what was covered, what was left, and any open findings in `PROGRESS.md` beside the targets. Read [progress.md](references/progress.md) first, and use its form. The next run starts from it.

Then tell the user, briefly:

- the subsystem, the check, and the planted bug that proved the target
- inputs run, inputs per second, coverage, and the exact command to run it again
- each finding, with its minimised input, its class from step 7, and how long the fuzzer took to reach it. Say so if you found it by reading the code instead. Replay every input exactly as you print it, because one shortened by hand may no longer fail
- what the target does **not** check

Then show the assertions from step 8, in a table grouped by function. Give each one's place, its code, and the promise that it rests on, and say which functions have none. Ask which to add: all, some, or none. Add only those that the user accepts. With nobody there to answer, list them in the report and add none.

Then offer, and wait for an answer before doing any of them: fix the bugs and keep each input as a regression test, turn the minimised corpus into an ordinary test suite, run for longer, add a nightly job, or build the next target, which you name.

## Sources

The advice comes from "[You Should Be Using Fuzzing](https://benmandrew.com/articles/you-should-be-using-fuzzing)". The C advice also draws on Chris Wellons' "[Tips for more effective fuzz testing with AFL++](https://nullprogram.com/blog/2025/02/05/)", and the advice on reading the corpus draws on "[The Day I Fell in Love with Fuzzing](https://nullprogram.com/blog/2019/01/25/)", by the same author. For one tool in depth, see the [Trail of Bits Testing Handbook](https://appsec.guide/docs/fuzzing/).

The ranking rests on three studies of real bugs:

- Weissberg et al., [*SoK: Where to Fuzz?*](https://arxiv.org/abs/2502.08341) (2024), compares ways to choose a target on 1,600 OSS-Fuzz crashes.
- Zhu and Böhme, [*Regression Greybox Fuzzing*](https://mboehme.github.io/paper/CCS21.pdf) (2021), shows that a project's first fuzzing bugs are mostly old ones.
- Böhme and Falk, [*Fuzzing: On the Exponential Cost of Vulnerability Discovery*](https://mboehme.github.io/paper/FSE20.EmpiricalLaw.pdf) (2020), measures the rising cost of each new bug.
