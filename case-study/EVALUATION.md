# Evaluation

Finished on 21 December 2026. Forty runs compared two agents with and without the skill at tag `eval-2026-12`, on ten projects. [`WRITEUP.md`](WRITEUP.md) gives the design, the results, and the limits. The plan as written before the runs is in this file at commit `47072b1`.

The plan also named real bugs and false alarms as measures. The write-up does not report them.

## Files

| Path | Contents |
| --- | --- |
| [`eval/eval.py`](eval/eval.py) | Runs every stage, from the Docker image to the report |
| [`eval/faults.py`](eval/faults.py) | Makes the hidden faults |
| [`eval/score.py`](eval/score.py) | Fuzzes each faulty version with a run's own script |
| [`eval/prompt.txt`](eval/prompt.txt) | The prompt for both conditions |
| [`eval/projects.json`](eval/projects.json) | Each project's commit and part, and the repairs to distortion |
| [`eval/Dockerfile`](eval/Dockerfile) | The image with every toolchain |
| [`eval/drivers`](eval/drivers) | The drivers that decide whether a fault changes a part's output |
| [`eval/faults`](eval/faults) | The faults for each project |
| [`eval/tests`](eval/tests) | Targets that stand in for a run, to test the scorer |
| [`eval/results`](eval/results) | `report.txt`, and each run's `run.json` and `score.json` |

Everything else goes in `eval/state/`, which git ignores. The session logs stay on the machine that ran them.

## Rerunning

This needs Docker and Python 3.11. The stages run in this order, and the two `run` stages spend tokens:

```sh
cd case-study/eval
./eval.py image
./eval.py prepare
./eval.py check
./eval.py faults
./eval.py schedule
./eval.py run claude
./eval.py run pi
./eval.py score
./eval.py report
```

The comment at the top of `eval.py` says what each stage does and where it finds each harness's token.
