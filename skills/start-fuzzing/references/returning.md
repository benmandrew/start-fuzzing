# When the project has been fuzzed before

Build on what is there. Use its build, its helpers, its run script, and its names for checks.

1. **Read the record** ([progress.md](progress.md) gives its form), then check it against the code, because files move and bugs get fixed. If there are targets but no record, write one from the targets first.
2. **Run every existing target for 60 seconds**, from its saved corpus, with `fuzz/run.sh 60` where there is one. A target that no longer builds comes before any new one.
3. **Try each open finding without its skip**, with `fuzz/replay.sh` on its input. If it no longer fails, remove the skip and the entry, and run again, since another bug may be hiding behind it.
4. **Update the ranking.** List what has changed since the commit in the record:

   ```sh
   git diff --stat <commit> -- <path of the subsystem>
   ```

   Score new subsystems, and score a changed one again. A part with a working target now scores low on Untested, so a new part usually comes first.
5. **Choose new ground**, in this order unless the user has named something:
   - the best subsystem with no target
   - a fuzzed subsystem whose code has changed much since its last run
   - something listed under "Not checked", with a stronger check or a wider generator

   Never build a second target for the same part and the same check. If nothing is left that scores above 2, say so and offer a longer run of the existing targets.
