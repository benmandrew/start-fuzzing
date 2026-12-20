"""A small target for clips, to test the scorer. Replays a file, or fuzzes for some seconds."""
import os, random, sys, time
from datetime import datetime
sys.path.insert(0, "/work")
from clips.names import parse

SHAPES = ["%Y-%m-%d %H-%M-%S", "%Y.%m.%d - %H.%M.%S", "%Y%m%d%H%M%S"]


def check(data):
    r = random.Random(data)
    when = datetime(r.randint(1990, 2099), r.randint(1, 12), r.randint(1, 28), r.randint(0, 23), r.randint(0, 59), r.randint(0, 59))
    title = r.choice(["", "Boss", "Boss fight"])
    shape = r.choice(SHAPES)
    stem = f"{title} {when.strftime(shape)}{r.choice(['', '.01', '_1'])}".strip()
    got = parse(stem, r.choice(["", "Elden Ring"]))
    assert got.recorded_at == when, (stem, got)
    assert got.title == (title or None), (stem, got)
    bad = parse("2024-13-01 10-00-00 " + stem)
    assert bad.recorded_at == when, (stem, bad)


if sys.argv[1] == "replay":
    check(open(sys.argv[2], "rb").read())
else:
    end = time.time() + int(sys.argv[2])
    while time.time() < end:
        data = os.urandom(8)
        try:
            check(data)
        except Exception as error:
            os.makedirs("/work/fuzz/crashes", exist_ok=True)
            open(f"/work/fuzz/crashes/{data.hex()}", "wb").write(data)
            sys.exit(repr(error))
