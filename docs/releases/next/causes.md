# corewait: cause rule and analyzer fixes

Package P1 of the plan. Branch `improve-1`.

## Added
- `WARN` lines in `show`: too few cycles samples for a cause (under 200 in the selection); `--hashes N` on a recording without energy.
- `fixtures/lcd/{busy,fpsum,neon,few,call}`, `fixtures/sol/{wall,merged}`, `fixtures/clones/{a,b}`, `fixtures/energy`, `fixtures/idiom/{vnni,a64rmw}`.
- `check.sh` hook: every `checks/*.sh` runs before both `ALL OK` exits; new steps 14b to 14h.
- `top` map of `check.sh`: `busy=busy` (for the `DEV-busy` fixtures).

## Changed
- `dep` is a latency-bound loop chain, not a recent register read (`docs/design.md`, Cause rule). `busy` and `dep` were inverted: a popcnt
  loop at ipc 4.57 read `dep` 99.9 %, a scalar FP sum at ipc 0.46 read `busy` 87.7 %.
- The `fn` table is sorted hottest first and cut at `--top` with `fn  ... N more`.
- `sol:` uses `elapsed_us` (else `time_us`) divided by `runs`, and prints `per run (N runs)` when `runs` > 1; mJ/hash has 3 decimals and is per run.
- `diff` matches functions on a normalized name (`.llvm.N` removed; `.constprop.N`, `.isra.N`, `.part.N`, `.lto_priv.N`, `.cold.N` lose N).
- AArch64 `fmla fmls mla mls sdot udot saba uaba bsl bit bif movk ins` and x86 `vpdp* vpmadd52* vpternlog*` read their destination.

## Fixed
- A non-numeric option value, an unknown `--flag` and a half `--bytes`/`--bw` pair exit 1 with `FAIL usage: ...` (they were a stack trace, an ignored
  argument and a silent exit 0).

## Known limits
- `dep` budgets may move: a budget file written under the old rule (a recent register read) measured something else; re-measure every `dep` line with `corewait show OUT --causes --fn FN`.
- The cause rule does not see a chain through a call, through memory at -O0, or carried by the caller's loop; latency classes are fixed, not per CPU; `fe` has no ground-truth probe.

## README limits
- A chain through a call, through memory at -O0 or carried by the caller's loop is invisible to `dep`; latency classes are fixed per class, not per CPU; `fe` is a counter reading without a probe that proves it.
- Loops over 4096 rows are not walked; flags and second destinations (`ldp`, post-index writeback) are not tracked.

## Verified

| Check | Result |
|---|---|
| `CW_NO_RECORD=1 ./check.sh` | ALL OK (see the commit bodies for each step's failure at the commit before) |
| `show fixtures/lcd/busy --fn busy_k --causes` | busy 100.0 % (was dep 99.9 %) |
| `show fixtures/lcd/fpsum --fn fpsum_k --causes` | dep 100.0 % (was busy 87.7 %) |
| every `*-fmachain` fixture | dep (five devices); chase and stream mem; branchy branch |
