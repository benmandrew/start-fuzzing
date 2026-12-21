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

- The **precondition**, on entry, says what the caller must provide. If it fails, the caller is wrong. When the caller is your harness, that is a false alarm, so build valid inputs. Preconditions earn their place on functions called from deeper in the program, which the harness cannot see (see [assertions.md](assertions.md)).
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

## Every case

If the inputs are few enough to list, such as every pair of options up to a small size, loop over all of them in an ordinary test. It ends, and it proves that the check holds for each one. Leave the fuzzer the inputs that you cannot list.

## Speed

A fuzzer catches a hang through its timeout, but it does not look for code that grows too fast. Count the steps in the inner loop, and crash above a bound set by the input's size, such as `steps <= 12 * n * log2(n)`. Use a count, because wall time is noisy. Cap inputs at a few hundred bytes, where the gap between `n log n` and `n²` is already wide.
