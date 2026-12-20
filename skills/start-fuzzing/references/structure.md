# Finding the part to fuzz

A whole program is rarely a good target. It is slow to start, it touches the disk and the network, most random input dies in its outer layers, and nobody can say in one sentence what its right answer is. A subsystem has none of these problems. Look for one that you can call directly and whose promise fits in a sentence.

## Split the program

List the subsystems, not the files. For each, write down:

- **What goes in:** text, bytes, a structure, or a state and a sequence of commands.
- **What it remembers** between calls.
- **What it promises.** Look in comments, names, assertions, error messages, tests, and constants such as `MAX_DEPTH` or `MIN_HEIGHT`. Phrases such as "never", "at most", "sorted", and "the same as" are checks waiting to be written.
- **What already tests it**, and which of its promises no test checks.

## Where to cut

| Kind of project | Fuzz | Leave out |
| --- | --- | --- |
| Library | Its public functions, above all those that take text or bytes | Functions that only forward to a dependency |
| Command-line tool | The function called after the arguments are read | Argument parsing, files, output |
| Web service | Request decoding, then the rules behind it with an in-memory store | Sockets, the framework, the real database |
| Compiler, formatter, or data pipeline | Each pass alone, then two passes that should cancel or agree | The tools that it runs at the end |
| Game or simulation | One system, such as movement, collision, or path finding, stepped from a generated state | Drawing, sound, input devices, the main loop |
| User interface | The function from state and event to the next state | Layout and drawing |
| Solver, search, or optimiser | The evaluator that scores an answer, then small problems against brute force | The long search itself |
| Embedded | Protocol and control code, compiled for this machine with a fake device | Hardware access |
| Several packages in one repository | One package, with its own build and tests | The rest |

A project often has several of these. Rank the parts together.

## Driving a part that keeps state

1. Read a small starting state from the input, within the limits that the rest of the program guarantees.
2. Read a short list of operations, such as steps, inserts, or moves, and apply them in order.
3. After each, check what must always hold.

Checks for a simulation or other numeric code:

- every value is finite, inside its documented range, and moves no faster than its documented rate
- the same start and the same steps give the same result twice
- saving and loading in the middle changes nothing
- moving, mirroring, or renaming the whole problem moves, mirrors, or renames the answer
- a total that should be conserved is conserved, within a stated rounding error

## When the whole program is right

Fuzz end to end when the program is small and quick, when the bugs you want live between the parts, or when another program does the same job and can be compared with it. Do it in-process if you can. A test that already runs the whole program on random input is no reason to skip its parts, since few of those runs go deep into any one of them.

## When there is no clean cut

The logic may be tangled with drawing, files, or a framework. In order of preference:

1. Build the surrounding object in memory once, and reuse or reset it for each input.
2. Reach an internal function through the language's test access, such as a test module, or by including the source file.
3. Replace the outside world with a fake that the project's tests already use.
4. Show the user the function that you would pull out, or expose behind `#[cfg(fuzzing)]`, and ask before you change their code.
