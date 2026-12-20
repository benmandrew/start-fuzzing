"""Compares CEGIW's answers with MTL's definitions, written out in full here.

Run from the root of a CEGIW checkout. Each trace is one string of 0s and 1s
for each proposition, and goes back to state LOOP after its last state.
"""

import pathlib
import subprocess
import sys
import tempfile

FAR = 12  # more steps than any trace here needs to repeat


def holds(f, trace, loop, t):
    op, *args = f
    if op == "prop":
        values = trace[args[0]]
        while t >= len(values):
            t -= len(values) - loop
        return values[t] == "1"
    if op == "not":
        return not holds(args[0], trace, loop, t)
    if op == "and":
        return all(holds(x, trace, loop, t) for x in args)
    if op == "X":
        return holds(args[0], trace, loop, t + 1)
    *parts, (low, high) = args
    for i in range(t + low, t + (low + FAR if high is None else high) + 1):
        if op == "F" and holds(parts[0], trace, loop, i):
            return True
        if op == "G" and not holds(parts[0], trace, loop, i):
            return False
        if op == "U":
            if holds(parts[1], trace, loop, i):
                return True
            if not holds(parts[0], trace, loop, i):
                return False
        if op == "R":
            if not holds(parts[1], trace, loop, i):
                return False
            if holds(parts[0], trace, loop, i):
                return True
    return op in "GR"


P, Q, R = ("prop", "p"), ("prop", "q"), ("prop", "r")
ALWAYS = (0, None)

# Formula, index of the interval to weaken, trace, loop, the formula as a
# function of that interval, and the intervals from least to most weakened.
WIDER = [(0, 0), (0, 1), (0, 2), (0, 3), (0, None)]
CASES = [
    (
        "F[0,0] p & (q R[0,1] r)", "0",
        {"p": "01", "q": "00", "r": "11"}, 1,
        lambda i: ("and", ("F", P, i), ("R", Q, R, (0, 1))), WIDER,
    ),
    (
        "F[0,0] p & G (q U r)", "0",
        {"p": "01", "q": "01", "r": "10"}, 0,
        lambda i: ("and", ("F", P, i), ("G", ("U", Q, R, ALWAYS), ALWAYS)), WIDER,
    ),
    (
        "F[0,0] p & G[1,∞] r", "0",
        {"p": "01", "r": "01"}, 0,
        lambda i: ("and", ("F", P, i), ("G", R, (1, None))), WIDER,
    ),
    (
        "!p R[1,2] (p R[0,0] p)", "1",
        {"p": "01"}, 0,
        lambda i: ("R", ("not", P), ("R", P, P, i), (1, 2)), [(0, 0)],
    ),
    (
        "G[0,1] (r R[1,∞] !q)", "0",
        {"q": "0001", "r": "0100"}, 0,
        lambda i: ("G", ("R", R, ("not", Q), i), (0, 1)),
        [(1, None), (1, 3), (1, 2), (1, 1)],
    ),
    (
        "X (F[0,0] p)", "0",
        {"p": "010"}, 0,
        lambda i: ("X", ("F", P, i)), WIDER,
    ),
]


def cegiw(formula, index, trace, loop):
    xml = "<counter-example>"
    for i in range(len(next(iter(trace.values())))):
        xml += "<node><state>"
        for name, values in trace.items():
            value = "TRUE" if values[i] == "1" else "FALSE"
            xml += f'<value variable="{name}">{value}</value>'
        xml += "</state></node>"
    xml += f"<loops> {loop} </loops></counter-example>"
    with tempfile.TemporaryDirectory() as folder:
        path = pathlib.Path(folder, "trace.xml")
        path.write_text(xml, encoding="utf-8")
        run = subprocess.run(
            [sys.executable, "-m", "src.analyse_cex", "--mtl", formula]
            + ["--de-bruijn", index, "--", str(path)],
            capture_output=True, text=True, check=False,
        )
    if run.returncode:
        return run.stderr.strip().splitlines()[-1].split(":")[0]
    last = run.stdout.strip().splitlines()[-1]
    return "none" if last.startswith("No suitable") else last


for formula, index, trace, loop, build, intervals in CASES:
    works = [i for i in intervals if holds(build(i), trace, loop, 0)]
    right = "none"
    if works:
        low, high = works[0]
        right = f"[{low},{'∞' if high is None else high}]"
    said = cegiw(formula, index, trace, loop)
    print(f"{'wrong' if said != right else 'RIGHT'}: {formula}: {said}, not {right}")
