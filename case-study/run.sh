#!/usr/bin/env bash
# Usage: run.sh NAME WORKDIR
# Clones one project from projects.txt at its pinned commit, and runs the skill
# on it in a new Claude Code session that loads no personal settings. Uses the
# version of the skill in skill/, which gave the published results. To try
# another, set SKILL to the folder that holds its skills/ and .claude-plugin/.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
skill=${SKILL:-$here/skill}
name=$1
work=$(cd "$2" && pwd)
read -r _ url commit < <(grep "^$name " "$here/projects.txt")

git clone --quiet "$url" "$work/$name"
git -C "$work/$name" checkout --quiet --detach "$commit"
git -C "$work/$name" remote remove origin

# A copy, so that editing the skill cannot change a session that is running.
mkdir "$work/$name.plugin"
cp -R "$skill/.claude-plugin" "$skill/skills" "$work/$name.plugin/"

# A temporary folder of its own, so that it finds nothing from earlier runs.
mkdir "$work/$name.tmp"
export TMPDIR="$work/$name.tmp"

cd "$work/$name"
claude --print --plugin-dir "$work/$name.plugin" --setting-sources project \
    --strict-mcp-config --permission-mode auto --model "${MODEL:-claude-sonnet-5-5}" \
    --output-format stream-json --verbose <"$here/prompt.txt" \
    >"$work/$name.jsonl"
