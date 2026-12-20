# Choosing a check

A fuzzer reports crashes. A check turns any other wrong behaviour into a crash.

## It does not crash

Free, and enough for a first run in C and C++ with sanitisers on. Two settings hide crashes:

- `NDEBUG` removes every C `assert`, and release builds often set it.
- A catch-all exception handler swallows failures, in the code or in the harness.

## Round trip

`decode(encode(x)) == x` for every `x`. This suits parsers with a printer, serialisers, compressors, and escaping functions.

In the other direction, text often changes shape legitimately, as with spaces or number formats. Compare the second trip with the first: `encode(decode(encode(decode(s)))) == encode(decode(s))`.

## Agreement with another implementation

Run both and compare the results. The other one can be a slow and obvious version that you write in ten lines, the version before an optimisation, or a library that does the same job.

When they differ, either may be wrong, or the specification may allow both. Read it before you call the difference a bug.

## Contract

State the function's promises as assertions:

- The **precondition**, on entry, says what the caller must provide. If it fails, the caller is wrong. When the caller is your harness, that is a false alarm, so build valid inputs. Preconditions earn their place on functions called from deeper in the program, which the harness cannot see (see [below](#assertions-in-the-projects-own-code)).
- The **postcondition**, on exit, says what the function delivers. If it fails, the function is wrong.

Make the postcondition as strong as the promise. "The output is sorted" also accepts an empty list. Ask: what wrong output would this still accept? Then add the missing part.

| Function | Weak | Strong |
| --- | --- | --- |
| Stable sort | In order | In order, with the same items, and ties in their first order |
| Deduplicate | No repeats | No repeats, and every input item is present |
| Parser | Returns a tree | Printing the tree and parsing it again gives the same tree |
| Cache | Returns a value | Returns what the uncached function returns |
| Allocator | Returns a pointer | The block is aligned, inside the heap, and overlaps no live block |

Keep expensive checks for the fuzzing build. A quadratic check on an input of 256 bytes costs little, but it would be ruinous in production.

## Assertions in the project's own code

A harness checks what goes into one function and what comes out. If `sort` calls `merge`, only an assertion inside `merge` can tell that `sort` passed it an unsorted half. These assertions change the project's source, so propose them, and wait for the user to accept them.

### Find them

Take every function that the target ran, from the coverage report, with the private helpers, and ask two questions of each:

- **Precondition:** what must be true on entry for it to work? Look at what its callers promise it.
- **Postcondition:** what is true when it returns, that a caller relies on?

Look at loops and data structures too. A loop can keep something true on every step, and a structure can have a rule that holds between calls, such as "each bracket points to its partner". Put the check for a structure in one function, and call it on entry to and exit from every function that changes the structure. Three passes over one list then give six calls, and the first to fail names the pass that broke it.

There is no fixed number. A small parser may give five and a compiler fifty. Most functions have none worth writing, so leave out whatever the type, the line above, or a sanitiser already guarantees. Keep those where all of these hold:

- **The project already makes the promise.** Quote the comment, the document, or the test, or point to the line that goes wrong without it, such as an array index that nobody checks. A guess is a false alarm in somebody else's program.
- **Only a bug can break it.** Bad input from outside needs an error, and an assertion would turn it into a crash.
- **It changes nothing.** It has no side effects, and a release build behaves the same without it.
- **It is cheap**, at most as slow as the function around it. Checking that a list is sorted makes a binary search linear. Put a slow check behind the fuzzing build, such as `#[cfg(fuzzing)]` in Rust, or `FUZZING_BUILD_MODE_UNSAFE_FOR_PRODUCTION` in C and C++.

Use what the project uses already. Otherwise take the form that a release build leaves out: `assert` in C and C++, which `NDEBUG` removes, and `debug_assert!` in Rust. Python's `assert` runs unless Python is started with `-O`. Go and JavaScript have no such form, so propose one there only if the project has its own.

### Try them before you propose them

1. Add them all to a temporary copy of the project.
2. Run the project's tests there, then the target for 60 seconds from its saved corpus. If one fails, either the promise is weaker than you thought or you have found a bug, so triage it like a crash. Drop the ones that were wrong. Keep one that is right apart from the others, marked "add with the fix", because it would stop a program that works today.
3. Look past the target. A clean run says nothing about inputs that the target never builds, such as an empty list, a finite trace, or an odd name. Read the function's other callers, and try one such input by hand for each assertion that could meet it. Drop the assertion if a valid input breaks it.
4. Break the code under a few of them, and see that they fire. Choose the ones whose promise is hardest to see in the code.
5. Compare the inputs per second with and without them. If the target runs at less than half its speed, move the slow ones behind the fuzzing build.

### Propose them

Put first those that the harness would miss, or would notice only much later. Group them by function, so that the user can accept a whole function at once. If there are more than 20, show the 20 that matter most, put the full list in `PROGRESS.md`, and say how many it holds. "All" then means the full list.

Once the user has chosen, add those to the project, then run its tests and the target again.

## Every case

If the inputs are few enough to list, such as every pair of options up to a small size, loop over all of them in an ordinary test. It ends, and it proves that the check holds for each one. Leave the fuzzer the inputs that you cannot list.

## Speed

A fuzzer catches a hang through its timeout, but it does not look for code that grows too fast. Count the steps in the inner loop, and crash above a bound set by the input's size, such as `steps <= 12 * n * log2(n)`. Use a count, because wall time is noisy. Cap inputs at a few hundred bytes, where the gap between `n log n` and `n²` is already wide.
