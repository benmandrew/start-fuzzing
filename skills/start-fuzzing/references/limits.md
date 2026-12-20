# Limits

Set a limit for each worker and one for the whole run.

## Each worker

| Tool | Time for one input | Memory | Length of the run |
| --- | --- | --- | --- |
| libFuzzer, cargo-fuzz, Atheris, Jazzer.js | `-timeout=5` | `-rss_limit_mb=1024` | `-max_total_time=60` |
| AFL++ | `-t 1000` (ms) | none by default, so cap the whole run | `-V 60` |
| Go | about 1 s, fixed | `GOMEMLIMIT=1GiB`, a soft limit | `-fuzztime=60s` |

The libFuzzer defaults are 1,200 s and 2,048 MB, which suit a server.

## The whole run

Linux, with a hard limit that covers child processes:

```sh
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 <command>
```

Anywhere with Docker: `docker run --memory=4g --memory-swap=4g --network=none ...`. `--network=none` also keeps the target off the network.

macOS has no equivalent, so use a container or one worker with a low limit.

When Linux runs out of memory, it kills a process of its own choosing, which may be the user's editor or terminal. A cap on the run keeps the damage inside it.

## Workers

Use at most half the cores on a machine that someone is using, under `nice`. Check that `workers * memory limit` fits in free memory, not in total memory.

## Disk

- A corpus shared by many workers grows fast. Merge it after each run (see [coverage.md](coverage.md)).
- Put the corpus, the logs, and any tools or packages that you install under an ignored folder beside the targets, and add it to `.gitignore`. A folder in `/tmp` is gone by the next run.
- Run `ulimit -c 0` first on Linux, so that crashes leave no core dumps.
