"""Prints what the part does with random road edges."""
import json
import random
import sys
import tempfile
from pathlib import Path

from wayfare import publish

rng = random.Random(int(sys.argv[1]))
tmp = Path(tempfile.mkdtemp())
for _ in range(int(sys.argv[2])):
    rows = []
    for i in range(rng.randrange(1, 9)):
        pts = [(rng.randrange(4) * 10, rng.randrange(2) * 10)]
        for _ in range(rng.randrange(0 if rng.random() < 0.1 else 1, 4)):
            pts.append(rng.choice([(x, y) for x in (0, 10, 20, 30) for y in (0, 10) if (x, y) != pts[-1]]))
        refs = rng.sample(["1", "2", "X3"], rng.randrange(1, 3))
        row = (i, rng.choice([7, 7, 8]), rng.choice([None, None, "High St"]), [p[0] for p in pts],
               [p[1] for p in pts], len(refs), refs, rng.choice([None, 5, 5]))
        rows.append(row)
        if rng.random() < 0.4:
            rows.append((i + 20, *row[1:3], row[3][::-1], row[4][::-1], *row[5:]))
    rng.shuffle(rows)
    out = publish.coalesce(rows)
    # In the form that export_edges_geojsonl writes, which merge_overview reads.
    publish._write_features(tmp / "in", iter(out))
    merged = publish.merge_overview(tmp / "in", tmp / "out").read_text()
    print(json.dumps([out, merged]))
