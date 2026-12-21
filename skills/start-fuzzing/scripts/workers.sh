#!/usr/bin/env bash
# Say how many fuzzing workers this machine can take, and how to cap the whole run.
# Usage: workers.sh [MEMORY_MB_PER_WORKER]   (default 1024, the skill's -rss_limit_mb)
# Rules from references/limits.md: at most half the cores, and workers * memory
# must fit in free memory, not total memory.
set -u
per=${1:-1024}
case "$per" in ''|*[!0-9]*) echo "workers: give the memory per worker in MB" >&2; exit 2 ;; esac

os=$(uname -s)
case "$os" in
    Linux)
        cores=$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc)
        free_mb=$(awk '/^MemAvailable:/ { print int($2 / 1024) }' /proc/meminfo)
        # A cgroup limit (a container) can be lower than what the host has free.
        for f in /sys/fs/cgroup/memory.max /sys/fs/cgroup/memory/memory.limit_in_bytes; do
            [ -r "$f" ] || continue
            lim=$(cat "$f")
            case "$lim" in ''|max|*[!0-9]*) continue ;; esac
            lim_mb=$((lim / 1048576))
            [ "$lim_mb" -lt "$free_mb" ] && free_mb=$lim_mb
        done
        ;;
    Darwin)
        cores=$(sysctl -n hw.ncpu)
        page=$(sysctl -n hw.pagesize)
        # Free, inactive, and purgeable pages can be handed out without swapping.
        free_mb=$(vm_stat | awk -v p="$page" '
            /^Pages free:/ || /^Pages inactive:/ || /^Pages purgeable:/ { gsub(/\./, "", $NF); n += $NF }
            END { print int(n * p / 1048576) }')
        ;;
    *)
        echo "workers: unknown system $os; use one worker" >&2
        echo "workers=1"
        exit 0
        ;;
esac

by_cores=$((cores / 2)); [ "$by_cores" -lt 1 ] && by_cores=1
by_memory=$((free_mb / per))
workers=$by_cores; [ "$by_memory" -lt "$workers" ] && workers=$by_memory

echo "cores=$cores"
echo "free_mb=$free_mb"
echo "memory_per_worker_mb=$per"
echo "workers=$workers"
if [ "$workers" -lt 1 ]; then
    echo "warning: free memory is below one worker's limit; lower the limit or free memory" >&2
fi

# A cap on the whole run, so that running out of memory kills the fuzzer and nothing else.
total_mb=$((workers * per)); [ "$total_mb" -lt "$per" ] && total_mb=$per
if [ "$os" = Linux ] && command -v systemd-run >/dev/null 2>&1 \
    && systemd-run --user --scope -q -p MemoryMax=64M true >/dev/null 2>&1; then
    echo "cap=systemd-run --user --scope -q -p MemoryMax=${total_mb}M -p MemorySwapMax=0 --"
elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    echo "cap=docker run --rm --memory=${total_mb}m --memory-swap=${total_mb}m --network=none (with the project mounted)"
else
    echo "cap=none: run one worker, and keep its memory limit low"
fi
[ "$os" = Linux ] && echo "note=run 'ulimit -c 0' first, so that crashes leave no core dumps"
exit 0
