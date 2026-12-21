#!/usr/bin/env bash
# fuzz/replay.sh FILE: build the target, then run one saved input with every check on.
# Exits 0 only if the input passes. The engine's details are in run.sh beside it.
exec "$(dirname "$0")/run.sh" --replay "$@"
