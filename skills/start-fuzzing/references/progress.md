# The record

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
