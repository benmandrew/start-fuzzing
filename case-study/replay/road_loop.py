"""Gives wayfare both directions of one closed loop, which should merge."""

from wayfare import publish

A, B, C = (0, 0), (10, 0), (10, 10)


def row(way, points):
    xs, ys = zip(*points)
    return (way, 1, None, list(xs), list(ys), 1, ["42"], 1)


print(len(publish.coalesce([row(1, [A, B, C, A]), row(2, [A, C, B, A])])))
