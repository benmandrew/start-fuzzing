# Assertions in the project's own code

A harness checks what goes into one function and what comes out. If `sort` calls `merge`, only an assertion inside `merge` can tell that `sort` passed it an unsorted half. These assertions change the project's source, so propose them, and wait for the user to accept them.

## Find them

1. **List every function that the target ran**, from the coverage report that [coverage-report.md](coverage-report.md) shows how to make. Include private and `static` helpers, and each pass of a longer process, which no harness calls directly.
2. **Ask two questions of each one:**
   - **Precondition:** what must be true on entry for it to work? Look at what its callers promise it.
   - **Postcondition:** what is true when it returns, that a caller relies on?

   Write an assertion for each answer that the types do not already guarantee. Where a function has nothing worth checking, write "none" and go on to the next.

Look at loops and data structures too. A loop can keep something true on every step, and a structure can have a rule that holds between calls, such as "each bracket points to its partner". Put the check for a structure in one function, and call it on entry to and exit from every function that changes the structure. Three passes over one list then give six calls, and the first to fail names the pass that broke it.

There is no fixed number. A small parser may give five and a compiler fifty. Most functions have none worth writing, so leave out whatever the type, the line above, or a sanitiser already guarantees. Keep those where all of these hold:

- **The project already makes the promise.** Quote the comment, the document, or the test, or point to the line that goes wrong without it, such as an array index that nobody checks. A guess is a false alarm in somebody else's program.
- **Only a bug can break it.** Bad input from outside needs an error, and an assertion would turn it into a crash.
- **It changes nothing.** It has no side effects, and a release build behaves the same without it.
- **It is cheap**, at most as slow as the function around it. Checking that a list is sorted makes a binary search linear. Put a slow check behind the fuzzing build, such as `#[cfg(fuzzing)]` in Rust, or `FUZZING_BUILD_MODE_UNSAFE_FOR_PRODUCTION` in C and C++.

Use what the project uses already. Otherwise take the form that a release build leaves out: `assert` in C and C++, which `NDEBUG` removes, and `debug_assert!` in Rust. Python's `assert` runs unless Python is started with `-O`. Go and JavaScript have no such form, so propose one there only if the project has its own.

## Try them before you propose them

1. Write them all as one patch, in a temporary folder outside the project.
2. Run the project's tests and the target in a copy: `scripts/in-copy.sh -p asserts.patch -- sh -c '<test command> && fuzz/run.sh 60'`. The target starts from its saved corpus. If one fails, either the promise is weaker than you thought or you have found a bug, so triage it like a crash. Drop the ones that were wrong. Keep one that is right apart from the others, marked "add with the fix", because it would stop a program that works today.
3. Look past the target. A clean run says nothing about inputs that the target never builds, such as an empty list, a finite trace, or an odd name. Read the function's other callers, and try one such input by hand for each assertion that could meet it. Drop the assertion if a valid input breaks it.
4. Break the code under a few of them, and see that they fire. Choose the ones whose promise is hardest to see in the code.
5. Compare the inputs per second with and without them, from `scripts/summarise.pl`. If the target runs at less than half its speed, move the slow ones behind the fuzzing build.

## Record and propose them

Record them in `PROGRESS.md`, in the form that [progress.md](progress.md) gives, with one row for each assertion and one line that names the functions with none. The project's own source does not change until the user accepts them.

Put first those that the harness would miss, or would notice only much later. Group them by function, so that the user can accept a whole function at once. If there are more than 20, show the 20 that matter most, put the full list in `PROGRESS.md`, and say how many it holds. "All" then means the full list.

Once the user has chosen, add those to the project, then run its tests and the target again.
