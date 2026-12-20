"""Runs in the container, in a throwaway copy of a project with its driver in place.

Makes small faults in the project's part, and keeps COUNT of them that build, end
in time, and change what the driver prints for some inputs, but for no more than
half. A fault that changes every input is too easy to say anything about a target.

Usage: faults.py CONFIG OUT COUNT
"""

import difflib
import json
import os
import random
import re
import subprocess
import sys
from pathlib import Path

SWAPS = [(" <= ", " < "), (" < ", " <= "), (" >= ", " > "), (" > ", " >= "), (" == ", " != "),
         (" != ", " == "), (" === ", " !== "), (" !== ", " === "), (" && ", " || "), (" || ", " && "),
         (" and ", " or "), (" or ", " and "), (" + ", " - "), (" - ", " + "), (" += ", " -= "),
         (" * ", " + "), ("true", "false"), ("false", "true"), ("True", "False"), ("False", "True"),
         ("continue", "break"), ("min(", "max("), ("max(", "min("), ("not ", ""), ("!", "")]
COMMENT = re.compile(r"^\s*(//|/\*|\*|#|\"\"\"|'''|use |import |from |@|assert|debug_assert)")
NUMBER = re.compile(r"(?<![\w.\"'x])(\d{1,3})(?![\w.\"'])")
STATEMENT = re.compile(r"^\s*(?!return|let |const |auto |int |double |char |size_t )[\w.*>\[\]()-]+"
                       r"(\(.*\)| [-+|&]?= .*);$")


def code_lines(path, functions):
    """The numbers of the lines that hold code, leaving out comments and tests."""
    lines = path.read_text().split("\n")
    inside, doc, found = not functions, False, []
    for i, line in enumerate(lines):
        if re.match(r"^#\[cfg\(test\)\]", line):
            break
        if functions and re.match(r"^\S", line) and not line.startswith(")"):
            inside = any(re.match(rf"def {f}\(", line) for f in functions)
        quotes = line.count('"""')
        was, doc = doc, doc ^ (quotes % 2 == 1)
        if inside and line.strip() and not was and not quotes and not COMMENT.match(line):
            found.append(i)
    return lines, found


def variants(line):
    """Every fault that this line allows."""
    code = re.split(r"\s(?://|# )", line)[0]
    for old, new in SWAPS:
        for m in re.finditer(re.escape(old), code):
            # Leaves `!=`, `!==`, and macro names such as `matches!` alone.
            if old == "!" and (code[m.end():m.end() + 1] in "=([ " or code[:m.start()][-1:].isalnum()):
                continue
            if old.isalpha() and (code[:m.start()][-1:].isalnum() or code[m.end():][:1].isalnum()):
                continue
            yield code[:m.start()] + new + line[m.end():]
    for m in NUMBER.finditer(code):
        for n in {int(m[1]) + 1, max(int(m[1]) - 1, 0)} - {int(m[1])}:
            yield code[:m.start()] + str(n) + line[m.end():]
    if STATEMENT.match(code):
        yield re.match(r"\s*", line)[0] + ";"


def shell(command, seconds):
    env = dict(os.environ, SEED="1", N=os.environ.get("N", "2000"), RAYON_NUM_THREADS="1")
    try:
        done = subprocess.run(["bash", "-o", "pipefail", "-c", command], env=env, timeout=seconds,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except subprocess.TimeoutExpired:
        return None, b"", b"timeout"
    return done.returncode, done.stdout, done.stderr


def main():
    config, out, count = json.loads(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3])
    for _ in range(2):  # The second build is the incremental one.
        code, _, err = shell(config["build"], 900)
        if code:
            sys.exit(f"the clean project does not build: {err.decode()[-2000:]}")
    code, clean, err = shell(config["drive"], 60)
    if code != 0 or shell(config["drive"], 60)[1] != clean:
        sys.exit(f"the driver fails or varies on the clean project: {code} {err.decode()[-2000:]}")
    clean = clean.split(b"\n")
    if "--check" in sys.argv:
        kinds = len(set(clean))
        print(f"driver: {len(clean) - 1} lines, {kinds} different, e.g. {clean[5][:150]!r}")
        return

    candidates = []
    for part in config["parts"]:
        lines, found = code_lines(Path(part), config.get("functions"))
        candidates += [(part, i, v) for i in found for v in sorted(set(variants(lines[i])))]
    random.Random(2026).shuffle(candidates)
    tried, dropped, used = 0, {"build": 0, "time": 0, "same": 0, "easy": 0}, set()
    kept = []
    for part, i, new in candidates:
        if len(kept) == count:
            break
        if (part, i) in used:
            continue
        tried += 1
        path = Path(part)
        before = path.read_text()
        lines = before.split("\n")
        old, lines[i] = lines[i], new
        after = "\n".join(lines)
        path.write_text(after)
        try:
            if shell(config["build"], 300)[0]:
                dropped["build"] += 1
                continue
            code, got, _ = shell(config["drive"], 60)
        finally:
            path.write_text(before)
        if code is None:
            dropped["time"] += 1
            continue
        got = got.split(b"\n")
        changed = sum(a != b for a, b in zip(clean, got)) + abs(len(clean) - len(got))
        share = changed / (len(clean) - 1)
        if changed == 0 or share > 0.5:
            dropped["same" if changed == 0 else "easy"] += 1
            continue
        used.add((part, i))
        kept.append({"file": part, "line": i + 1, "old": old.strip(), "new": new.strip(),
                     "share": round(share, 4)})
        patch = difflib.unified_diff(before.splitlines(True), after.splitlines(True),
                                     f"a/{part}", f"b/{part}")
        (out / f"{len(kept):02}.patch").write_text("".join(patch))
    (out / "faults.json").write_text(json.dumps(
        {"candidates": len(candidates), "tried": tried, "dropped": dropped, "kept": kept}, indent=1))
    print(f"{len(kept)} kept of {tried} tried, from {len(candidates)}; dropped {dropped}")


main()
