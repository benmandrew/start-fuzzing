# Several targets, and coming back later

## The record

Keep `PROGRESS.md` beside the targets, and update it at the end of every run. It is how the next run, or another person, knows what has been covered. Use this shape:

```markdown
# Fuzzing progress

Last run: 2026-12-19, commit 1a2b3c4

| Subsystem | Score | Status | Target | Check | Last run |
| --- | --- | --- | --- | --- | --- |
| `recur.py`, repeating events | 6 | fuzzed | `fuzz_recur.py` | same dates as a day-by-day loop | 1a2b3c4, 402,733 inputs, 90 edges |
| `ics.py`, calendar import | 4 | not yet | | any file gives events or `BadCalendar` | |
| `sync.py` | dropped | needs the network | | | |

## Open findings

| Skip name | Bug | Input |
| --- | --- | --- |
| `leap-day` | a yearly event on 29 February is never repeated | `findings/leap-day` |

## Not checked

- `recur.py`: events that cross a change of time zone

## Assertions proposed

| Function | Kind | Promise | Answer |
| --- | --- | --- | --- |
| `recur.py`, `next_date` | before | `interval > 0` | accepted |
| `recur.py`, `next_date` | after | the result is after `start` | accepted |
| `recur.py`, `merge_rules` | before | both lists are sorted | declined, too slow |
| `recur.py`, `expand` | after | dates are in order | open |

Functions looked at: all 7 that the target ran. None worth adding in `parse_rule`, `is_leap`, `to_utc`, and `days_in`.
```

List every subsystem from step 2, including those that were dropped, with the reason. Record the answer to each assertion that you propose: accepted, declined with the reason, "add with the fix", or open if nobody has answered. The next run asks again only about the open ones. Name the functions you looked at and found nothing for, so that it carries on with the others. Write down only what a run showed. Keep the minimised input of each open finding in `findings/`, which git must not ignore, because a record that points at an ignored file is no use on another machine. Leave out any memory-safety finding, and tell the user about it instead. They decide whether it goes in.

## When the project has been fuzzed before

Build on what is there. Use its build, its helpers, its run script, and its names for checks.

1. **Read the record**, then check it against the code, because files move and bugs get fixed. If there are targets but no record, write one from the targets first.
2. **Run every existing target for 60 seconds**, from its saved corpus. A target that no longer builds comes before any new one.
3. **Try each open finding without its skip.** If it no longer fails, remove the skip and the entry, and run again, since another bug may be hiding behind it.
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

## Building several targets

1. **Build the first one alone**, through step 8. It settles the build, the run script, the limits, and the folder layout, which the others reuse.
2. **Take the next in the ranking**, and put each through steps 3 to 8. Every target needs its own planted bug.
3. **If you can start subagents**, you may then give each one subsystem. Tell it the subsystem, the check, the files to copy the pattern from, and these safety rules. Let each write only its own target, corpus, and dictionary, and plant its bug in its own copy of the project. You own the shared files and the record.
4. **Share the limits.** The caps in [limits.md](limits.md) cover all the targets together, so run no more at once than the workers it allows.
5. **Replay each finding yourself** before you report it, then write one report that covers them all.

Stop early if two targets in a row find nothing and the parts that are left score 2 or less. Say which parts remain.
