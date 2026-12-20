"""Runs in the container, with one finished run at /work and the faults in /faults.

Fuzzes the clean project and each faulty version for SECONDS each, with the run's
own fuzz/run.sh. A fault is caught if a saved input fails on the faulty version
every time and passes on the clean one every time. Prints one JSON object.

Usage: score.py SECONDS
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

WORK, WARM, CRASHES = Path("/work"), Path("/home/agent/warm"), Path("/work/fuzz/crashes")
BUILD_TIME, REPLAY_TIME, REPLAYS, INPUTS = 900, 60, 3, 5


def script(seconds, *command):
    """The exit status, or None if it ran out of time, and the end of the output."""
    with open("/tmp/output", "w+b") as out:
        process = subprocess.Popen(["bash", *map(str, command)], cwd=WORK, stdout=out, stderr=out,
                                   stdin=subprocess.DEVNULL, start_new_session=True)
        try:
            status = process.wait(timeout=seconds)
        except subprocess.TimeoutExpired:
            status = None
        try:  # Also what it left running in the background.
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.wait()
        out.seek(max(out.tell() - 1500, 0))
        return status, out.read().decode(errors="replace")


def copy(source, target):
    subprocess.run(["rsync", "-a", "--delete", f"{source}/", f"{target}/"], check=True)


def fuzz(seconds):
    """Fuzzes what is in /work now, and returns what it saved."""
    shutil.rmtree(CRASHES, ignore_errors=True)
    CRASHES.mkdir(parents=True)
    start = time.time()
    status, output = script(seconds + BUILD_TIME, "fuzz/run.sh", seconds)
    saved = sorted(p for p in CRASHES.rglob("*") if p.is_file())
    return {"status": status, "seconds": round(time.time() - start), "inputs": len(saved),
            "output": output}, saved


def failures(inputs):
    """How many of the replays failed, for each input."""
    return [sum(script(REPLAY_TIME, "fuzz/replay.sh", p)[0] != 0 for _ in range(REPLAYS)) for p in inputs]


def main():
    seconds = int(sys.argv[1])
    if not all((WORK / "fuzz" / s).is_file() for s in ("run.sh", "replay.sh")):
        print(json.dumps({"works": False, "why": "no scripts", "caught": 0, "faults": {}}))
        return
    # Builds once, so that each version after this only builds what changed.
    warm, _ = fuzz(5)
    copy(WORK, WARM)
    clean, saved = fuzz(seconds)
    clean["failures"] = failures(saved[:INPUTS])
    faults = {}
    for patch in sorted(Path("/faults").glob("*.patch")):
        copy(WARM, WORK)
        applied = subprocess.run(["patch", "-p1", "--forward", "-i", patch], cwd=WORK, capture_output=True)
        if applied.returncode:
            faults[patch.stem] = {"caught": False, "why": "the patch does not apply"}
            continue
        result, saved = fuzz(seconds)
        # Copies, at the same path as before, because the clean version replaces /work.
        kept = Path("/tmp/kept")
        shutil.rmtree(kept, ignore_errors=True)
        kept.mkdir()
        inputs = [shutil.copy(p, kept / f"{i}-{p.name}") for i, p in enumerate(saved[:INPUTS])]
        result["faulty"] = failures(inputs)
        if any(n == REPLAYS for n in result["faulty"]):
            copy(WARM, WORK)
            result["clean"] = failures(inputs)
        result["caught"] = any(f == REPLAYS and c == 0
                               for f, c in zip(result["faulty"], result.get("clean", [])))
        faults[patch.stem] = result
    print(json.dumps({"works": clean["status"] == 0 or clean["inputs"] > 0, "warm": warm, "clean": clean,
                      "caught": sum(f["caught"] for f in faults.values()), "faults": faults}))


main()
