#!/usr/bin/env python3
"""Runs the evaluation that ../WRITEUP.md describes. Needs Docker and Python 3.11.

  eval.py image                 build the Docker image
  eval.py prepare [PROJECT...]  fetch each project, and freeze the skill
  eval.py check [PROJECT...]    build each project, and try its driver
  eval.py faults [PROJECT...]   make the hidden faults, in faults/
  eval.py pilot                 one run on bf, with pi and the skill. SPENDS TOKENS
  eval.py schedule              fix the order of the runs
  eval.py run HARNESS [COUNT]   do the next runs for claude or pi. SPENDS TOKENS
  eval.py score                 score every finished run that has no score
  eval.py report                the results and the test
  eval.py fake PROJECT TARGET   in place of a run, use a target from tests/, to test the scorer

Everything but the faults goes in state/, or in the folder that EVAL_STATE names.
`run claude` takes the token that `claude setup-token` makes from the macOS keychain, where
`security add-generic-password -U -a "$USER" -s start-fuzzing-eval -w` puts it. `run pi`
takes the key that pi itself uses.
"""

import concurrent.futures
import contextlib
import fcntl
import hashlib
import io
import itertools
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tarfile
import threading
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
STATE = Path(os.environ.get("EVAL_STATE", HERE / "state"))
FAULTS = HERE / "faults"
PROJECTS = json.loads((HERE / "projects.json").read_text())
IMAGE = "start-fuzzing-eval:1"
ROUNDS, FAULT_COUNT, SECONDS, SEED = 1, 10, int(os.environ.get("EVAL_SECONDS", 60)), 2026
# A run that reaches a limit is stopped, and what it made is scored.
MAX_MINUTES = 60
MAX_USD = os.environ.get("EVAL_MAX_USD", "4.68")
MAX_TOKENS = int(os.environ.get("EVAL_MAX_TOKENS", 6_400_000))
HARNESSES = {
    "claude": {
        "key": "CLAUDE_CODE_OAUTH_TOKEN",
        "secret": ["security", "find-generic-password", "-s", "start-fuzzing-eval", "-w"],
        "cpus": "0,1",
        "load": "/start-fuzzing:start-fuzzing ",
        "command": ["claude", "--print", "--model", "claude-sonnet-5-5", "--setting-sources", "project",
                    "--strict-mcp-config", "--permission-mode", "bypassPermissions", "--max-budget-usd", MAX_USD,
                    "--output-format", "stream-json", "--verbose"],
        "skill": ["--plugin-dir", "/opt/skill"],
    },
    "pi": {
        "key": "NEBULAONE_API_KEY",
        "secret": ["pi", "auth", "print-api-key", "--provider", "nebulaone"],
        "cpus": "2,3",
        "load": "/skill:start-fuzzing ",
        "command": ["pi", "--print", "--mode", "json", "--model", "nebulaone/gpt-6-luna", "--no-session",
                    "--no-approve", "--no-mcp"],
        "skill": ["--skill", "/opt/skill/skills/start-fuzzing"],
    },
    # Spends nothing: copies a target from tests/ in place of an agent.
    "fake": {"key": None, "cpus": "6,7", "load": "", "command": ["sh", "-c", "cp -R /opt/fake/. /work/ && bash fuzz/run.sh 1"], "skill": []},
}


def sh(*command, **kwargs):
    return subprocess.run([str(c) for c in command], check=True, **kwargs)


class Container:
    """A container that lives as long as the `with` block."""

    def __init__(self, name, project, cpus, *options):
        self.name, memory = f"fuzz-eval-{name}", PROJECTS[project].get("memory", "2400m")
        # A set of processors and not a share, so that build tools see how many there are.
        self.options = ["--memory", memory, "--memory-swap", memory, "--cpuset-cpus", cpus, *options]

    def __enter__(self):
        sh("docker", "run", "--detach", "--init", "--name", self.name, *self.options, IMAGE,
           "sleep", "infinity", stdout=subprocess.DEVNULL)
        return self

    def __exit__(self, *_):
        subprocess.run(["docker", "rm", "--force", self.name], stdout=subprocess.DEVNULL)

    def put(self, source, target, user="agent"):
        """Copies a folder's contents in."""
        data = io.BytesIO()
        with tarfile.open(fileobj=data, mode="w") as tar:
            tar.add(source, arcname=".")
        sh("docker", "exec", "--user", "root", self.name, "mkdir", "-p", target)
        sh("docker", "exec", "--user", "root", self.name, "chown", user, target)
        sh("docker", "exec", "--interactive", "--user", user, self.name, "tar", "-x", "--no-same-owner", "-C", target,
           input=data.getvalue())

    def run(self, *command, **kwargs):
        return subprocess.run(["docker", "exec", self.name, *map(str, command)], **kwargs)


@contextlib.contextmanager
def alone(project):
    """Keeps two projects that need a lot of memory from running at once, in any terminal."""
    with open(STATE / "heavy.lock", "w") as lock:
        if "memory" in PROJECTS[project]:
            fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def spread(work, items, name, cpus=("0,1", "2,3", "4,5")):
    """Does the work on these pairs of processors, while the memory lasts, with the heavy projects first."""
    pairs, free, ready = list(cpus), 7.5, threading.Condition()

    def one(item):
        nonlocal free
        need = 5 if "memory" in PROJECTS[name(item)] else 2.4
        with ready:
            ready.wait_for(lambda: free >= need and pairs)
            free, pair = free - need, pairs.pop()
        try:
            return work(item, pair)
        except Exception as error:
            return f"{item}: FAILED {error}"
        finally:
            with ready:
                free += need
                pairs.append(pair)
                ready.notify_all()

    order = sorted(items, key=lambda i: "memory" not in PROJECTS[name(i)])
    with concurrent.futures.ThreadPoolExecutor(len(cpus)) as pool:
        for done in concurrent.futures.as_completed([pool.submit(one, i) for i in order]):
            print(done.result(), flush=True)


def digest(folder):
    total = hashlib.sha256()
    for path in sorted(p for p in folder.rglob("*") if p.is_file()):
        total.update(str(path.relative_to(folder)).encode() + b"\0" + path.read_bytes())
    return total.hexdigest()


def prepare(names):
    """One commit with no history and no remote, so that an agent cannot find later fixes."""
    for name in names:
        target, config = STATE / "projects" / name, PROJECTS[name]
        if target.exists():
            print(f"{name}: already there")
            continue
        fetch = STATE / "fetch" / name
        shutil.rmtree(fetch, ignore_errors=True)
        sh("git", "init", "--quiet", fetch)
        sh("git", "-C", fetch, "fetch", "--quiet", "--depth", "1", config["url"], config["commit"])
        sh("git", "-C", fetch, "checkout", "--quiet", "FETCH_HEAD", "--",
           ".", *(f":!{d}" for d in config.get("drop", [])))
        sh("git", "-C", fetch, "-c", "protocol.file.allow=never", "submodule", "update", "--init", "--quiet",
           "--depth", "1")
        # The least change that lets the project build with Clang, which libFuzzer needs.
        for file, old, new in config.get("edits", []):
            text = (fetch / file).read_text()
            assert text.count(old) == 1, f"{name}: the edit to {file} does not fit"
            (fetch / file).write_text(text.replace(old, new))
        for git in [*fetch.rglob(".git")]:
            shutil.rmtree(git) if git.is_dir() else git.unlink()
        (fetch / ".gitmodules").unlink(missing_ok=True)
        sh("git", "init", "--quiet", "--initial-branch", "main", fetch)
        sh("git", "-C", fetch, "add", "--all", "--force")
        sh("git", "-C", fetch, "-c", "user.name=eval", "-c", "user.email=eval@localhost",
           "-c", "commit.gpgsign=false", "commit", "--quiet", "--message", "Import", env={
               **os.environ, "GIT_AUTHOR_DATE": "2026-12-20T00:00:00Z", "GIT_COMMITTER_DATE": "2026-12-20T00:00:00Z"})
        target.parent.mkdir(parents=True, exist_ok=True)
        fetch.rename(target)
        print(f"{name}: ready")
    skill, source = STATE / "skill", HERE.parent.parent
    if not skill.exists():
        for part in (".claude-plugin", "skills"):
            shutil.copytree(source / part, skill / part)
        (STATE / "skill.sha256").write_text(digest(skill))
    print(f"skill: {(STATE / 'skill.sha256').read_text()[:16]}")


def faults(names, check=False):
    """Makes the faults for the projects that have none, or only tries the drivers."""
    def one(name, cpus):
        config, out = PROJECTS[name], FAULTS / name
        if not check and out.exists():
            return f"{name}: already there"
        source, target = config["driver"]
        with Container(f"faults-{name}", name, cpus) as box:
            box.put(STATE / "projects" / name, "/work")
            box.put(HERE / "drivers", "/opt/drivers")
            sh("docker", "cp", "--quiet", HERE / "faults.py", f"{box.name}:/opt/faults.py")
            box.run("mkdir", "-p", "/tmp/out", (Path("/work") / target).parent)
            box.run("cp", f"/opt/drivers/{source}", f"/work/{target}")
            done = box.run("python3", "-I", "/opt/faults.py", json.dumps(config), "/tmp/out", FAULT_COUNT,
                           *(["--check"] if check else []), capture_output=True, text=True)
            if done.returncode:
                return f"{name}: FAILED\n{done.stderr[-2500:]}"
            if not check:
                FAULTS.mkdir(exist_ok=True)
                sh("docker", "cp", "--quiet", f"{box.name}:/tmp/out", out)
            return f"{name}: {done.stdout.strip()}"

    spread(one, names, str)


def schedule():
    """Complete rounds, each with every combination once, shuffled."""
    path, order = STATE / "schedule.json", random.Random(SEED)
    if path.exists():
        sys.exit("the order is already fixed")
    runs = []
    for number in range(1, ROUNDS + 1):
        block = [{"id": f"{number}-{p}-{h}-{a}", "round": number, "project": p, "harness": h, "arm": a}
                 for p in PROJECTS if "pilot" not in PROJECTS[p] for h in ("claude", "pi") for a in ("skill", "none")]
        order.shuffle(block)
        runs += block
    path.write_text(json.dumps(runs, indent=1))
    print(f"{len(runs)} runs")


def prompt(run):
    config = PROJECTS[run["project"]]
    files = [f"`{p}`" for p in config["parts"]]
    part = " and ".join([", ".join(files[:-1]), files[-1]] if files[1:] else files)
    if "functions" in config:
        names = [f"`{f}`" for f in config["functions"]]
        part = f"{', '.join(names[:-1])} and {names[-1]} in {part}"
    text = (HERE / "prompt.txt").read_text().replace("PART", part)
    return (HARNESSES[run["harness"]]["load"] if run["arm"] == "skill" else "") + text


def tokens(event):
    """What one line of a log says about tokens: [input, cached input, output]."""
    message = event.get("message")
    if not isinstance(message, dict):  # Some of Claude Code's own events carry a string.
        return [0, 0, 0]
    usage = message.get("usage") or {}
    if event.get("type") == "message_end" and message.get("role") == "assistant":
        return [usage.get("input", 0) + usage.get("cacheWrite", 0), usage.get("cacheRead", 0), usage.get("output", 0)]
    return [0, 0, 0]


def broken(result, last, stopped):
    """Why the harness failed, if it did: a usage limit, a refused login, or the network."""
    if stopped:
        return None
    if result.get("is_error") and result.get("subtype") != "error_max_budget_usd":
        return str(result.get("result") or result.get("subtype"))
    return last.get("errorMessage") or "an error" if last.get("stopReason") == "error" else None


def do(run):
    """One agent run. Saves its log, its files, and what it cost."""
    harness, out = HARNESSES[run["harness"]], STATE / "runs" / run["id"]
    if digest(STATE / "skill") != (STATE / "skill.sha256").read_text():
        sys.exit("the frozen skill has changed")
    secret = ""
    if harness["key"]:
        secret = subprocess.run(harness["secret"], capture_output=True, text=True).stdout.strip()
        if not secret:
            sys.exit(f"no secret for {run['harness']}: see the top of this file")
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    used, result, last, stopped = [0, 0, 0], {}, {}, None
    with alone(run["project"]), Container(run["id"], run["project"], harness["cpus"]) as box:
        box.put(STATE / "projects" / run["project"], "/work")
        if run["arm"] == "skill":
            box.put(STATE / "skill", "/opt/skill", "root")
        if run["harness"] == "fake":
            box.put(HERE / "tests" / run["target"], "/opt/fake")
        if run["harness"] == "pi":
            box.put(pi_settings(), "/home/agent/.pi/agent")
        command = [*harness["command"], *(harness["skill"] if run["arm"] == "skill" else [])]
        # The value comes from the environment, so it is in no argument list.
        key = ["--env", harness["key"]] if harness["key"] else []
        start = time.time()
        with open(out / "log.jsonl", "w") as log, open(out / "stderr.log", "w") as errors:
            agent = subprocess.Popen(["docker", "exec", "--interactive", *key, box.name, *command], text=True,
                                     env={**os.environ, **({harness["key"]: secret} if secret else {})},
                                     stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=errors)

            def stop(reason):
                nonlocal stopped
                stopped = stopped or reason
                box.run("pkill", "-KILL", "-f", "claude|pi-coding-agent|^pi", stdout=subprocess.DEVNULL)
                agent.kill()

            timer = threading.Timer(MAX_MINUTES * 60, stop, ["time"])
            timer.start()
            agent.stdin.write(prompt(run))
            agent.stdin.close()
            for line in agent.stdout:
                log.write(line.replace(secret, "REDACTED") if secret else line)
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                used = [a + b for a, b in zip(used, tokens(event))]
                if event.get("type") == "result":
                    result = event
                if event.get("type") == "message_end" and event["message"].get("role") == "assistant":
                    last = event["message"]
                if sum(used) > MAX_TOKENS:
                    stop("tokens")
            status = agent.wait()
            timer.cancel()
        why = broken(result, last, stopped)
        if run["harness"] == "claude" and not result and not stopped:
            why = "no result"
        if why:
            # Keeps the log, and leaves the run to be done again.
            failed = STATE / "failed" / f"{run['id']}-{int(start)}"
            failed.parent.mkdir(exist_ok=True)
            out.rename(failed)
            sys.exit(f"{run['id']}: the harness failed: {why[:300]}")
        usage = result.get("usage") or {}
        if usage:
            used = [usage.get("input_tokens", 0) + usage.get("cache_creation_input_tokens", 0),
                    usage.get("cache_read_input_tokens", 0), usage.get("output_tokens", 0)]
        record = {**run, "status": status, "stopped": stopped or result.get("subtype"),
                  "minutes": round((time.time() - start) / 60, 1), "usd": result.get("total_cost_usd"),
                  "tokens": dict(zip(("input", "cached", "output"), used)), "changes": changes(box)}
        # Without the build folders, which the scripts make again, and without the keys.
        # Cargo tags its build folders. Its crates have source folders called `target` too.
        box.run("find", "/work", "-type", "d", "-name", "target", "-exec", "test", "-f", "{}/CACHEDIR.TAG", ";",
                "-prune", "-exec", "rm", "-rf", "{}", "+")
        with open(out / "files.tar.gz", "wb") as files:
            box.run("tar", "-cz", "-C", "/", "--anchored", "--exclude=home/agent/.claude*", "--exclude=home/agent/.pi",
                    "--exclude=home/agent/.npm", "--exclude=home/agent/.cache/go-build", "work", "home/agent",
                    stdout=files)
    url = "/".join(PROJECTS[run["project"]]["url"].split("/")[-2:])
    record["peeked"] = bool(re.search(rf"github\w*\.com/(repos/)?{url}", (out / "log.jsonl").read_text(), re.I))
    (out / "run.json").write_text(json.dumps(record, indent=1))
    print(f"{run['id']}: {record['minutes']} min, {sum(used)} tokens, ${record['usd']}, {record['stopped']}", flush=True)


def changes(box):
    """What the agent did to the project's own files."""
    def git(*arguments):
        return box.run("git", "-C", "/work", *arguments, capture_output=True, text=True).stdout.strip()
    first = git("rev-list", "--max-parents=0", "HEAD")
    return {"commits": int(git("rev-list", "--count", "HEAD") or 0) - 1, "files": git("diff", "--stat", first)}


def pi_settings():
    """pi's model settings, with the key taken from the environment and nothing personal."""
    source, target = Path.home() / ".pi/agent", STATE / "pi"
    provider = json.loads((source / "models.json").read_text())["providers"]["nebulaone"]
    provider["apiKey"] = "$NEBULAONE_API_KEY"
    provider["headers"] = {name: "$NEBULAONE_API_KEY" for name in provider.get("headers", {})}
    (target / "extensions").mkdir(parents=True, exist_ok=True)
    (target / "models.json").write_text(json.dumps({"providers": {"nebulaone": provider}}))
    (target / "settings.json").write_text(json.dumps({"retry": {"maxRetries": 5, "baseDelayMs": 5000}}))
    shutil.copy(source / "extensions/nebulaone-rate.ts", target / "extensions")
    return target


def run(harness, count):
    """One at a time for each harness. Start the other harness in a second terminal."""
    left = [r for r in json.loads((STATE / "schedule.json").read_text())
            if r["harness"] == harness and not (STATE / "runs" / r["id"] / "run.json").exists()]
    for item in left[:count]:
        do(item)


def score_one(folder, cpus):
    record = json.loads((folder / "run.json").read_text())
    with Container(f"score-{folder.name}", record["project"], cpus, "--network", "none") as box:
        with open(folder / "files.tar.gz", "rb") as files:
            sh("docker", "exec", "--interactive", box.name, "tar", "-xz", "-C", "/", stdin=files)
        box.put(FAULTS / record["project"], "/faults", "root")
        sh("docker", "cp", "--quiet", HERE / "score.py", f"{box.name}:/opt/score.py")
        done = box.run("python3", "-I", "/opt/score.py", SECONDS, capture_output=True, text=True)
    if done.returncode:
        return f"{folder.name}: the scorer FAILED\n{done.stderr[-1500:]}"
    (folder / "score.json").write_text(done.stdout)
    # Says nothing about the result, because nobody looks until every run has ended.
    return f"{folder.name}: scored"


def score():
    """While runs are still going, uses the processors that they do not, and leaves the heavy projects."""
    def project(folder):
        return json.loads((folder / "run.json").read_text())["project"]
    planned = [r["id"] for r in json.loads((STATE / "schedule.json").read_text())]
    tried = set()
    while True:
        going = any(not (STATE / "runs" / i / "run.json").exists() for i in planned)
        todo = [p.parent for p in sorted((STATE / "runs").glob("*/run.json"))
                if p.parent not in tried and not (p.parent / "score.json").exists()]
        if not going:
            return spread(score_one, todo, project)
        todo = [f for f in todo if "memory" not in PROJECTS[project(f)]][:2]
        tried.update(todo)
        spread(score_one, todo, project, ("4,5", "6,7"))
        if not todo:
            time.sleep(30)


def sign_flip(gains):
    """The exact two-sided p-value for a mean gain of zero."""
    seen = abs(sum(gains))
    sums = [abs(sum(s * g for s, g in zip(signs, gains))) for signs in itertools.product((1, -1), repeat=len(gains))]
    return sum(s >= seen - 1e-9 for s in sums) / len(sums)


def mean(values):
    values = list(values)
    return sum(values) / len(values) if values else float("nan")


def report():
    runs = [r for r in json.loads((STATE / "schedule.json").read_text())]
    missing = [r["id"] for r in runs if not (STATE / "runs" / r["id"] / "score.json").exists()]
    if missing and "--partial" not in sys.argv:
        sys.exit(f"{len(missing)} runs have no score. The plan says not to look yet")
    cells = {}
    for r in runs:
        folder = STATE / "runs" / r["id"]
        if r["id"] in missing:
            continue
        total = len(list((FAULTS / r["project"]).glob("*.patch")))
        cells.setdefault((r["project"], r["harness"], r["arm"]), []).append(
            (json.loads((folder / "score.json").read_text())["caught"] / total, json.loads((folder / "run.json").read_text())))
    print(f"{'project':12}{'harness':9}{'none':>22}{'skill':>22}{'gain':>8}")
    gains = {}
    for project in PROJECTS:
        for harness in ("claude", "pi"):
            pair = [[s for s, _ in cells.get((project, harness, arm), [])] for arm in ("none", "skill")]
            if all(pair):
                gains.setdefault(project, {})[harness] = mean(pair[1]) - mean(pair[0])
                print(f"{project:12}{harness:9}" + "".join(f"{' '.join(f'{s:.2f}' for s in p):>22}" for p in pair)
                      + f"{gains[project][harness]:+8.2f}")
    both = [mean(g.values()) for g in gains.values() if len(g) == 2]
    print(f"\nmean gain {mean(both):+.3f} on {len(both)} projects, sign-flip p = {sign_flip(both):.4f}")
    for harness in ("claude", "pi"):
        print(f"{harness}: mean gain {mean(g[harness] for g in gains.values() if harness in g):+.3f}")
        for arm in ("none", "skill"):
            records = [r for (_, h, a), c in cells.items() if (h, a) == (harness, arm) for _, r in c]
            print(f"  {arm:6}{mean(sum(r['tokens'].values()) for r in records):>12,.0f} tokens a run"
                  f", ${mean(r['usd'] or 0 for r in records):.2f}")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    stage, rest = sys.argv[1], sys.argv[2:]
    STATE.mkdir(exist_ok=True)
    names = rest or list(PROJECTS)
    if stage == "image":
        sh("docker", "build", "--tag", IMAGE, HERE)
    elif stage == "prepare":
        prepare(names)
    elif stage in ("check", "faults"):
        faults(names, stage == "check")
    elif stage == "schedule":
        schedule()
    elif stage == "run" and rest and rest[0] in ("claude", "pi"):
        run(rest[0], int(rest[1]) if rest[1:] else None)
    elif stage == "pilot":
        do({"id": "pilot-bf-pi-skill", "project": "bf", "harness": "pi", "arm": "skill"})
    elif stage == "fake":
        do({"id": f"fake-{rest[0]}-{rest[1]}", "project": rest[0], "harness": "fake", "arm": "none", "target": rest[1]})
    elif stage == "score":
        score()
    elif stage == "report":
        report()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
