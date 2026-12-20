I built one fuzz target for the parse-then-format pipeline, and it found real bugs, several of which break working assembly. I fixed none of them and changed no project code; everything new is in `fuzz/`, uncommitted.

**Until these are fixed, don't run `nasfmt` on several files at once without a clean commit to go back to.** That mode overwrites the originals with the output.

## Target
- **Subsystem:** `parser::parse` followed by `formatter::format`, with and without `--upper`. The parser and operand formatting tied for top score (6 of 6), and this covers both.
- **Checks:** no panic, code tokens unchanged apart from allowed case changes, comment text unchanged, and a second format changes nothing.
- **Proof it works:** in a copy of the project I made it silently drop a fifth operand. Starting from an empty corpus, the target caught that after 145,834 inputs.
- **Last clean runs:** with the known bugs skipped, 791,780 inputs in 2 minutes (about 6,500 per second, 2,151 edges), then another 199,565 after reformatting the target.

```sh
FUZZ_SKIP=column0,size-prefix,operator-split,dash-name,backslash,indented-label,data-wrap,glued-operand,label-body,directive-symbol fuzz/run.sh 120
```

Without `FUZZ_SKIP` it stops at a known bug almost at once. `fuzz/replay.sh <file>` replays one input.

## Confirmed bugs
Each was reproduced through the `nasfmt` command. `\n` marks a newline.

**Changes or breaks the program** (checked with NASM 3.02, except the last row):

| Input | Output and effect | How found |
| --- | --- | --- |
| `    db "\\", "a-b"\n` | the string becomes `"a - b"`. It still assembles, **with different bytes** | reading |
| `section .note.GNU-stack\n` | `.note.GNU - stack`: assembles with warnings, into a different section | reading |
| `    MyLoop:\n    dec ecx\n    jnz MyLoop\n` | the label becomes `myloop:`, so `MyLoop` is undefined | fuzzer, 3,297 inputs |
| `    call near_f\n` | `call near _f`. Any operand starting `byte`, `word`, `near`, `far` and so on is split | fuzzer, 1,602 inputs (also seen by reading) |
| `    dd 7//2\n` | `7 / / 2`: NASM error | fuzzer, 852 inputs or fewer |
| `    dq 1.5e+1\n` | `1.5e + 1`: NASM error | reading |
| `    dd -7 %% 2\n` | `-7%%2`: NASM error | reading |
| `    push[V]\n` | `push[v]`: the symbol is renamed | fuzzer led me to it |
| `    MyLabel\n` | `mylabel` (a label without a colon) | reading |

**Wrong layout, unstable output or crash:**

| Input | Effect | How found |
| --- | --- | --- |
| `ret\nx\n`, or any instruction in column 0 | read as a label, so a second run can change the file again | fuzzer, first seconds |
| `a: cmovge eax, eax\n    mov eax, 1\n` | column widths change on the second run | fuzzer, about 1,200 inputs |
| `fuzz/findings/data-wrap` | a long wrapped comment in a data block shifts alignment on the second run | fuzzer, about 600 inputs |
| `    struc rest\n` | `rest` is read as a data directive (upper-cased with `--upper`); contrived | fuzzer, about 98,000 inputs |
| a 70,000-character mnemonic | panic at `formatter/line.rs:22` | reading |

**Docs disagree with the code:** the README says `nasfmt file.s` formats in place, but with one file it prints to stdout. The tests rely on the printing.

## What the target does not check
- **Alignment:** columns are checked only by formatting twice, so a consistently wrong layout passes.
- **Spacing that keeps the same tokens:** it misses the `.note.GNU-stack` and `%%` bugs above.
- **Labels without colons:** it can't tell them from instructions, so it allows their case to change.
- **Invalid input:** I had to add an approximate filter for input NASM would reject, which may also reject some valid code.
- **Backslash bug:** the saved input fails the check, but the fuzzer didn't rediscover it in about 326,000 inputs.
- **`main.rs`:** file writing, `--check` and the diff output are not fuzzed.
- **Skipped inputs:** each skip could hide a second bug of the same kind.

The record for next time is `fuzz/PROGRESS.md`, and the inputs are in `fuzz/findings/`. I used NASM from the Nix store without adding it to your profile.

I can do any of these next if you like:
- fix the bugs, keeping each input as a regression test (I'd start with the four silent or common ones: backslash, section name, indented label, size prefix)
- turn the corpus into an ordinary test suite
- run the target for longer, or add a nightly CI job
- build a second target for `main.rs`'s write and `--check` behaviour, using temporary files
