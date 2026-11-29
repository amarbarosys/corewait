# corewait devices

`corewait bw DEV` = sequential read GB/s: N `cwprobe stream` processes released together, each on its own buffer, summed.
The buffer is `--n` MB per process (desktop 256, others 64). "1t" on a phone is pinned like `record` pins (the first cpu
mask `taskset` accepts), so it is the same core the stream probe ran on; 2t and up are unpinned. `show --bw` takes the
column that matches the question (a single-threaded kernel: 1t; a threaded one: all).

| device | cpu | 1t | 2t | 4t | all threads | measured | pinned core (1t) |
|---|---|---|---|---|---|---|---|
| desktop | 7800X3D, Zen 4, DDR5, 16 threads | 49.3 | 54.8 | 54.2 | 55.5 | 2026-10-21 | none |
| laptop | i5-6200U, Skylake, 4 threads | 16.5 | 23.8 | 27.0 | 27.5 | 2026-10-21 | none |
| flip | Z Flip4, X2/A710/A510, 6 usable cpus | 13.0 | 41.1 | 44.2 | 46.9 | 2026-10-21 | cpu 5 (A710): cpu 7 and 6 were isolated |
| xiaomi | 17 Ultra, Oryon, 8 cpus | 72.5 | 70.8 | 69.3 | 66.6 | 2026-10-21 | none |
| oneplus | 7T Pro, A76/A55, Android 12 | 15.8 | 19.6 | 19.6 | 19.4 (6t) | 2026-10-30 | none |
| firestick | Fire TV Stick 4K 2nd gen, 4x A55, 32-bit, Android 11 | 1.0 | 2.5 | 2.8 | 2.8 (4t) | 2026-11-23 | none |

- Xiaomi: the numbers were measured before the phone dropped off wifi (adb offline, 2026-10-21 23:30). Its fixtures keep
  the stat.tsv without `time_us` (no `--bytes` on them), and the re-record plus a fresh bw are **PENDING (device
  offline)**, not failed. `check-live.sh xiaomi` prints PENDING and exits 0 while it is not attached; `CW_XIAOMI_ADB=ip:port`
  points the device table at the new wireless-debugging port.
- Desktop 1t varied from 46.0 to 57.7 over five runs (load average 3-20 from other sessions); the table keeps the first run (49.3),
  which `check.sh` step 7 reads. Laptop 1t: 15.9 to 16.5; flip 1t 11.5 to 13.0 depending on which core taskset accepted.
- Aggregate bandwidth falls slightly past one process on the desktop-class phone (Oryon one core streams 70 GB/s, near the
  memory limit) and on the desktop it saturates at 55 GB/s (7800X3D, two DDR5 channels, fabric limit).
- The stream probe's own GB/s while profiled (`fixtures/*-stream/run.txt`) agrees with 1t within 30%: desktop 42.9 vs
  49.3, laptop 15.1 vs 16.5, flip 12.6 vs 13.0, xiaomi 68.5 vs 72.5 (`check-live.sh`).
- Counters: see the table below; a Skylake `perf` run multiplexes the 7 stat events (perf scales them), the
  Zen 4 summary uses the PipelineL1 events over 6 slots per cycle, ARM over cycles.

## Counters per device (measured 2026-10-21, user-space counters, no root)

| device | name | how | profiler | per-process counters that work |
|---|---|---|---|---|
| desktop 7800X3D (Zen 4, AVX-512) | desktop | local | `perf` (paranoid 2: use `:u` events) | cycles, instructions, cache-misses; Zen 4 `ex_ret_*`, `de_dis_*`, `ls_*`. No generic stalled-cycles. |
| laptop i5-6200U (Skylake, AVX2) | laptop | ssh `$CW_LAPTOP_SSH` | `perf` 7.2.6  | cycles, instructions, `topdown-fetch-bubbles`, `-recovery-bubbles`, `-slots-issued` |
| Xiaomi 17 Ultra (Oryon, SVE2, SME) | xiaomi | adb `$CW_XIAOMI_ADB` (wifi) | `/system/bin/simpleperf` | cpu-cycles, instructions, raw-stall-backend, raw-stall-frontend, raw-stall-backend-mem, raw-l1d-cache-refill, raw-l2d-cache-refill (all `:u`) |
| Galaxy Z Flip4 (X2/A710/A510) | flip | adb `$CW_FLIP_ADB` | `/system/bin/simpleperf` | the same set as Xiaomi |
| OnePlus (A76) | oneplus | adb `$CW_ONEPLUS_ADB` | simpleperf | the phone set; Android 12 simpleperf: no `report --print-event-count`, record uses `-n` |
| Fire TV Stick 4K 2nd gen (A55, armv8l) | firestick | adb `$CW_FIRESTICK_ADB` (USB) | simpleperf (Android 11) | cpu-cycles, instructions, raw-stall-backend, raw-stall-frontend, raw-bus-access-rd, raw-br-mis-pred-retired, raw-l1d-cache-refill; `raw-stall-backend-mem` reads 0 |

What the `mem` samples count (the sampled event of the `mem` role in `corewait`, period in raw events):

| device | `mem` event | counts | period |
|---|---|---|---|
| desktop (Zen 4) | raw `event=0x44,umask=0xfe` (`ls_any_fills_from_sys`) | every cache fill from beyond the local L2: L3, another CCX, DRAM | 4000 |
| laptop (Skylake) | raw `event=0xd1,umask=0x08` (`mem_load_retired.l1_miss`) | loads that missed L1 | 20000 |
| phones, Fire TV Stick | `raw-stall-backend-mem` and `raw-bus-access-rd` (two sampled events in one role) | cycles the backend stalls on memory, plus bus read accesses | 1000000 each |

The desktop used to count `ls_any_fills_from_sys.dram_io_all`, DRAM fills only: a miss stream that fits the 96 MB L3
(chase over 16 MB or 4 MB) had no `mem` samples and read `dep`. On the Fire TV Stick `raw-stall-backend-mem` reads 0, so
only the bus reads count there. `stat.tsv` also holds `elapsed_us`, the wall time of the run (`perf stat duration_time`;
simpleperf: the total test time), next to `time_us`, the task-clock summed over threads.

## Fire TV Stick (firestick)

- The stick runs a 32-bit userland on a 64-bit core (`uname -m` armv8l, ABI armeabi-v7a), so no aarch64 binary runs.
  Mojo has no ARM32 target (`mojo build --target-triple armv7a-...`: "No available targets are compatible"), so
  `corewait build firestick` compiles `probes/cwprobe32.c`, the C twin of `cwprobe.mojo` (same five kernels, names,
  arguments and output line), with the NDK's armv7a clang (`-mcpu=cortex-a55 -mfpu=neon`).
- Android 11's `simpleperf stat` rejects `--` before the command; `record` accepts it. `stat` now takes the command
  without it, on every device.
- `raw-stall-backend-mem` counts 0 on this core, so `backend-mem` is 0.0 % in the run line and the cause of a memory
  stall comes from the `raw-bus-access-rd` samples. Record with `CW_DIV=50` (the periods suit a fast core): the
  chase probe's hot row was `busy` at the default periods (8 memory samples, `fe`/`br` near zero) and `mem` at `CW_DIV=50`
  (12,279 samples, 8.8 M memory events on that row).
- Stream buffers are 32 MB per process (the stick has 2 GB shared with the UI). `bw` measures 4t once on a 4-cpu device.
- The stick is shared: its load average was 22 during the first measurements (the launcher was being measured by
  another job), so the bandwidth row is a floor. Two runs: 1t 1.1 and 1.0, 4t 2.7 and 2.8 GB/s; one earlier 4t run read 1.1.

`simpleperf stat -a` and kernel samples need root: always profile a command you start (`-- cmd`), with `:u` events.
`simpleperf record -e cpu-cycles:u -- cmd` works on both phones (133 / 61 samples on `dd`).

Remote targets come from `CW_*` variables or `~/.config/corewait/devices.env` (see the top of `corewait`).
The phone lock lives in `$CW_LOCK_DIR` (default `~/.cache/corewait`); point it at a shared folder when other tools drive the same phone.

## Live gate (`./check-live.sh DEV|all`)

Probes: chase (mem), stream (mem, bw 1t within 30 %), fmachain (dep), branchy (branch), busy (busy: four independent integer sums over a
4 KB table, ipc well above 2). Run on 2026-11-29 on a loaded box (desktop load average 20 to 31); the busy ipc is the `run:` line of
`show --fn busy_k --causes`.

| device | chase stream fmachain branchy | busy_k ipc | state |
|---|---|---|---|
| desktop | LIVE OK | 3.2 to 4.9 | busy reads busy with the v1.3.0 analyzer (was dep 68 %); the bw step failed 2 of 3 runs at load 20 to 31 |
| laptop | LIVE OK | 3.3 to 4.1 | busy reads busy with the v1.3.0 analyzer (was dep 72 %) |
| flip | LIVE OK | 4.8 | busy reads busy (69 %); not rerun with the v1.3.0 analyzer (absent) |
| oneplus | chase reads dep, not mem | 3.6 | busy reads busy (77 %); chase: `raw-stall-backend-mem` reads 0.0 % here, so only bus reads count, 7 samples at period 1000000, under the 10-sample floor (also with the probe of v1.2.0) |
| xiaomi | **UNVERIFIED** (absent, PENDING) | not measured | `CW_LIVE_PLAN=1 ./check-live.sh xiaomi` prints the plan only |
| firestick | **UNVERIFIED** (absent, PENDING) | not measured | probe built (`corewait build firestick`); its `CW_LIVE_PLAN` checks the C twin `probes/cwprobe32.c` for freshness |
