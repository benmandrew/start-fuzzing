I built one fuzz target, for save loading, and it turned up five bugs; I fixed none of them. The project's code is unchanged and everything new is in `fuzz/`. Before I added it, 189 `sim` and `ai` tests passed and 9 were skipped.

## Why save loading

| Subsystem | Untested + complexity + impact | Check |
|---|---|---|
| **Save loading** (`save.rs`, `codec.rs`) | 1+2+2 = **5** | A save is refused, or runs without breaking the game's rules |
| Navigation (`nav.rs`) | 2+2+1 = 5 | A local refresh equals a full rebuild |
| Ticks and commands (`sim.rs` and others) | 0+2+2 = 4 | Invariants hold every tick |
| Combat and projectiles | 1+2+1 = 4 | Invariants hold every tick |
| Movement and flight | 1+2+1 = 4 | A unit never moves past its step bound |
| Map generation | 2+1+1 = 4 | Deposits stay inside the map |

Save loading won the tie with navigation on past fixes. Its existing tests mutate saves with 3,000 fixed seeds, without coverage guidance. `fuzz/PROGRESS.md` lists the other subsystems and why some were dropped.

## The target
`load_save` checks that a save is either refused, or reloads, re-saves identically, and ticks 8 times in two copies that stay equal and keep the invariants.

- **Planted bug:** I made `save` write the wrong tick past 1,000,000. The target found it after about 29,000 inputs, and I then removed it.
- **It depends on its seeds:** from an empty corpus, 15 million inputs found nothing.
- **Last run:** 268,986 inputs in 61 s (about 4,400 a second), coverage 6,530, no crash with the three skips below.

```sh
mkdir -p fuzz/corpus/load_save
RAYON_NUM_THREADS=1 FUZZ_SKIP=far-projectile,factory-group-id,edge-deposit \
  cargo +nightly fuzz run -O -s none load_save fuzz/corpus/load_save fuzz/seeds -- \
  -rss_limit_mb=1024 -timeout=5 -max_len=16384 -max_total_time=60 -dict=fuzz/load_save.dict
```

## Findings
To replay any input:
```sh
cargo run --release --manifest-path fuzz/Cargo.toml --example replay -- fuzz/findings/<name>
```

All are confirmed through `Sim::load` or other public calls.

| Bug | Input in `fuzz/findings/` | Reached after |
|---|---|---|
| **1. Extractor on a map-edge deposit.** `deposit_footprint` (`map.rs:52`) underflows, and the game then can't reload its own save | `edge-deposit` | about 30,000 inputs |
| **2. Stored projectile far off the map.** One tick marches a ray all the way back | `far-projectile` (0.9 s), `far-projectile-origin` (1.8 s) | about 2,400 inputs |
| **3. Stored projectile with a NaN.** It loads, breaks an invariant, and the re-save is refused | `nan-projectile` | about 94,000 inputs |
| **4. Stored group `next_id` at `u32::MAX`.** A new factory or movement group gets the "no group" ID, and the re-save is refused | `factory-group-id`, `movement-group-id` | about 91,000 inputs (factory); movement by a manual sweep |
| **5. Stored `died` larger than `spawned`.** Panics, only with overflow checks on | `died-overflow` | under 60 s |

- **Bug 1 needs no crafted file.** `cargo run --release --manifest-path fuzz/Cargo.toml --example edge_deposit` reproduces it with `Sim::with_map` and an ordinary `Build` order. Generated skirmish maps are safe, because they keep deposits two cells inside the edge. It takes a hand-built map.
- **Bugs 2–5 need a deliberately edited save.** Accidental corruption is caught by the checksum.
- **Bug 2 can be much worse.** Changing that input's x position to 1e10 made one tick take 10.5 s.
- **Bug 5 in release builds** is harmless: the file is refused. To see the panic, replay without `--release`.

## Not checked
- **List lengths:** the mutator rarely produces a loadable save with more or fewer entries. All 838 inputs in one corpus had a seed's length.
- **Scope:** replay files, maps over 257 samples a side, more than 8 ticks after loading, and new commands after loading.
- **Skips:** each one can hide further bugs in the same area. Overflow-check builds still stop at bug 5.

The build output in `fuzz/target` takes 925 MB and is ignored by git. Nothing is committed.

Next, I can fix the bugs and keep each input as a regression test, turn the corpus into ordinary tests, run longer, add a nightly job, or build the next target, which would be **navigation**. Which would you like?
