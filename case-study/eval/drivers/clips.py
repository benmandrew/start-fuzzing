"""Prints what the part does with random file names."""
import random
import sys

from clips.names import parse

PIECES = ["2024-05-01 21-33-12", "20240501213312", "2024.05.01 - 21.33.12", "2024-13-01 10-00-00",
          "2023_12_31_23h59m58", "20231231_235958", "Elden Ring", "elden ring", "DVR", "DVRs", ".01",
          "_1", "-2", "1234", " ", " ", "_", "(", ")", "boss fight", "7", "é", "Portal 2", "99"]
rng = random.Random(int(sys.argv[1]))
for _ in range(int(sys.argv[2])):
    stem = "".join(rng.choice(PIECES) for _ in range(rng.randrange(1, 8)))
    print(repr(parse(stem, rng.choice(["", "Elden Ring", "Portal 2", "7"]))))
