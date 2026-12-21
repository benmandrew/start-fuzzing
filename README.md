# start-fuzzing

A skill for coding agents that takes a project from no fuzzing to one working fuzz target.

It surveys your code, ranks the subsystems where fuzzing pays most, and asks which to build. Then it writes one target, plants a bug to prove that the target can find one, and runs it within limits on time and memory. For each crash, it works out whether a real caller could cause it.

It covers C, C++, Rust, Go, Python, JavaScript, and TypeScript, with pointers for other languages. "[You Should Be Using Fuzzing](https://benmandrew.com/articles/you-should-be-using-fuzzing)" explains the ideas behind it.

The version at tag `eval-2026-12` was tested on ten projects in Claude Code with Claude Sonnet 5.5 and in [`pi`](https://github.com/earendil-works/pi) with GPT-6 Luna. Targets written with the skill caught a mean of 23 percentage points more planted faults than targets written without it (p = 0.016). [`case-study/WRITEUP.md`](case-study/WRITEUP.md) gives the design and the results.

## Install

```sh
claude plugin install start-fuzzing --marketplace benmandrew/start-fuzzing
```

For Codex, Gemini CLI, or another agent that reads [Agent Skills](https://agentskills.io) from `~/.agents/skills`, copy the folder there:

```sh
git clone https://github.com/benmandrew/start-fuzzing
mkdir -p ~/.agents/skills
cp -R start-fuzzing/skills/start-fuzzing ~/.agents/skills/
```

## Use

Ask your agent to start fuzzing the project. In Claude Code you can also run `/start-fuzzing:start-fuzzing`.

It builds one target by default. Ask for more with a number, the name of a part, or "all". Run it again later and it carries on from `PROGRESS.md`, a record that it keeps beside the targets: it checks the old targets and the open bugs, then picks a part that has not been fuzzed.

## Safety

The skill tells the agent to read a target's whole call path before running it, to refuse code that can reach the network, credentials, or your files, and to cap every run. These are instructions to a model, so read the target yourself before you run it on anything that matters. The skill changes none of your existing code and opens no issues unless you agree. After a target works, it proposes assertions for the functions that the target ran, and adds only those that you accept.

## Sources

The C advice also draws on Chris Wellons' "[Tips for more effective fuzz testing with AFL++](https://nullprogram.com/blog/2025/02/05/)", and the advice on reading the corpus on his "[The Day I Fell in Love with Fuzzing](https://nullprogram.com/blog/2019/01/25/)". For one tool in depth, see the [Trail of Bits Testing Handbook](https://appsec.guide/docs/fuzzing/). The ranking of subsystems rests on three studies of real bugs:

- Weissberg et al., [*SoK: Where to Fuzz?*](https://arxiv.org/abs/2502.08341) (2024)
- Zhu and Böhme, [*Regression Greybox Fuzzing*](https://mboehme.github.io/paper/CCS21.pdf) (2021)
- Böhme and Falk, [*Fuzzing: On the Exponential Cost of Vulnerability Discovery*](https://mboehme.github.io/paper/FSE20.EmpiricalLaw.pdf) (2020)
