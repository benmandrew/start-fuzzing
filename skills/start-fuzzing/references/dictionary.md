# Building a dictionary

A dictionary is a list of tokens that the fuzzer inserts into inputs. Build one for any target that reads text or a file format. A target that builds numbers or structures from the bytes does not need one.

## Collect the tokens

1. **The source.** List every short string in the subsystem, then keep those that the code compares with its input. Adjust the quotes and the file names for the language:

   ```sh
   grep -rhoE '"([^"\\]|\\.){1,24}"' src | sort | uniq -c | sort -rn
   ```

   Look as well for single characters in a `switch`, names in a set, map, or enum, and magic numbers. From a regular expression, take the fixed parts: `/timeout=(\d+)ms/` gives `timeout=` and `ms`.

2. **The format.** Add the syntax that the code never spells out, such as closing tags, escapes, separators, and comment markers. A library that does the parsing hides all of these. AFL++ keeps [ready-made dictionaries](https://github.com/AFLplusplus/AFLplusplus/tree/stable/dictionaries) for JSON, SQL, HTML, PNG, and about 80 other formats.

3. **Edge values.** Add what breaks this kind of code: `-1`, `0`, `1e999`, `NaN`, the largest integer and one more, `%00`, and a digit or space that is not ASCII.

4. **Past bugs.** Add the pieces of any input that has failed before.

Leave out error messages, log text, and file names, because the fuzzer wastes a share of its changes on each entry. Keep a token to about 2 to 16 bytes, and split a longer one into its parts. A hundred good entries are plenty.

## Write the file

One token to a line, in double quotes, with an optional name. Comments start with `#`:

```
# sections
"[server]"
key="timeout="
"\x89PNG"
"\x0a"
```

Only three escapes exist: `\\`, `\"`, and `\xNN`. Write a newline as `\x0a` and every byte outside ASCII in hex. libFuzzer refuses to start on a bad line and gives its number. AFL++ warns and carries on without the line, and it drops a raw non-ASCII byte without a word. `scripts/check-dict.pl` finds both, and warns about tokens that are too long, too short, or repeated.

The `fuzz/run.sh` templates pass `fuzz/<name>.dict` when it exists. Otherwise, pass the file with `-dict=<file>` to the libFuzzer family, which includes cargo-fuzz, Atheris, and Jazzer.js, or with `-x <file>` to AFL++. Go's fuzzer has no dictionary, so put each token in a seed with `f.Add`.

## Let the tools help

- **AFL++ writes one while it compiles.** Build with `AFL_LLVM_DICT2FILE=/full/path/auto.dict` and `AFL_LLVM_DICT2FILE_NO_MAIN=1` set, using `afl-clang-fast`. It collects the constants that the code compares with, and libFuzzer can read the file too.
- **libFuzzer prints a "Recommended dictionary"** when a run ends. Copy any token from it that makes sense, and ignore short runs of binary.

## Check that it works

- Look for `ManualDict` in libFuzzer's log, which marks a new input made with one of the tokens. If it never appears, the tokens do not match what the code expects.
- If coverage stalls, find the branch that is never passed and add its token.
- Keep the file next to the target, and commit both.

How much it helps depends on what the fuzzer can see by itself. In C and C++, libFuzzer also watches calls such as `memcmp` and `strstr`, so it learns many tokens alone. It learns almost none from a regular expression or a set lookup, or from Rust's merged comparisons.
