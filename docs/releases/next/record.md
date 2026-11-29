# Record driver (package P2), for the next release notes

The bash driver `corewait`: the desktop `mem` event, wall time, short kernels, fast disassembly, a safe `merge`, the NDK
check, the energy note and plug-ins. Checked by `checks/record.sh`.

## Changes

### Added
- `stat.tsv` has `elapsed_us`, the wall time of the program (`perf stat duration_time`, a pass of its own because perf 7.3
  reads it as 0 next to other events; a phone copies `time_us`). `time_us` stays the task-clock summed over threads.
- Automatic sizing of a run with under 1000 cycles samples: one `CW_DIV` for all roles, then the command repeated R times
  in one profiler session. It prints `auto: CW_DIV=N, R runs (first run: S cycles samples)`; `stat.tsv` gets `runs R` and
  every counter is a total over `runs`. `CW_AUTO=0` or an explicit `CW_DIV` is the old behaviour byte for byte;
  `--no-stat` and `--pid` print `WARN record: S cycles samples, try CW_DIV=N`.
- `merge` writes `runs` (sum of the inputs, a missing line counts 1).
- `CW_NDK`, `CW_RAPL`, `CW_OBJDUMP`, `CW_AUTO`; plug-in dispatch: `corewait CMD` runs `libexec/corewait-CMD`, `--help` lists its
  `# corewait ...` lines.
- `checks/record.sh` and `checks/short.c` (a 1.3 ms branch kernel).

### Changed
- Desktop `mem` counts raw event 0x44 umask 0xfe (every fill from beyond the local L2), period 4000, not `dram_io_all`.
- `objdump_of` disassembles only the address ranges of the sampled symbols (`llvm-nm`), then keeps the same blocks as before.
- `build()` takes the NDK from `CW_NDK`, `ANDROID_NDK_HOME`, else the newest under `/opt/android-sdk/ndk`, and checks it first.

### Fixed
- A miss stream that fits the 96 MB L3 read `dep` (chase --n 4: mem 0.0 %, dep 100.0 %), now `mem`.
- `merge` summed recordings of different binaries or periods; it now stops with `FAIL merge` naming both directories.
- A 1.3 ms kernel read `busy` 100 % from one sample.
- A missing NDK showed up after the Mojo build, at the link step.
- A RAPL file that could not be read gave no energy line and no reason.

## Verified

Desktop 7800X3D, load average 18 to 55 from other jobs, so counts vary run to run.

| Check | Result |
|---|---|
| `bash checks/record.sh`, every step failed at HEAD | ok, all steps; controls `keep-causes`, `auto-off`, `auto-none` pass at HEAD by design |
| `chase_k` mem share, `--n 256 / 16 / 4`, before | 99.5 % (416 samples), 99.5 % (231), 0.0 % (0, dep 100.0 %) |
| `chase_k` mem share, `--n 256 / 16 / 4`, after | 100.0 % (1770 samples), 100.0 % (6132), 100.0 % (7775) |
| top cause of chase, stream, fmachain, branchy with the new event | mem, mem, dep, branch (branchy mem 0 to 63 % in 14 runs at period 4000, 0 to 27 % in 18 runs at 5000 and 6000) |
| two stream threads, `time_us / elapsed_us` | 1.97 (HEAD: no `elapsed_us`) |
| `merge` of desktop-chase and laptop-chase | `FAIL merge: ... differ in sha256`; other `p_cycles`: `FAIL merge: ... differ in p_cycles (record both with the same CW_DIV=N)` |
| `merge` of two records, then of that and a third | `runs 2`, then `runs 3`; `elapsed_us` is the sum |
| short kernel (`short.c 200000`, 1.3 ms), desktop | `auto: CW_DIV=4, 84 to 125 runs`, 1083 to 1604 cycles samples, `short_k` branch 97 to 98 % (HEAD: busy 100 % of one sample) |
| short kernel, Z Flip4 over adb (simpleperf) | `auto: CW_DIV=4, 125 runs`, 958 samples, branch 100 % |
| short kernel, laptop over ssh | `auto: CW_DIV=4, 42 runs`, branch 92 %, `elapsed_us` present |
| 0.5 s probe | unchanged: `p_cycles 1000000`, no `auto:` line, no `runs` |
| ranged `objdump.txt` against `CW_OBJDUMP=full` | byte for byte equal: libpython, libcrypto, libc, cwprobe-desktop, libLLVM |
| disassembly step, whole file / ranged | libLLVM.so 31.9 s / 4.5 s; whole `record --no-stat --dso libLLVM` 30.7 s / 3.6 s (HEAD in the plan: 53.8 s); libpython 1.16 s / 1.45 s (one 4.8 MB block); cwprobe-desktop 0.20 s / 0.16 s; peak RSS is the mapped file, 172 MB either way |
| `CW_NDK=/nonexistent ./corewait build flip` | exit 1 in 0.005 s, `FAIL build: no NDK clang at ... (set CW_NDK)` |
| unreadable `CW_RAPL` file | one `note: no energy line: PATH is not readable` |
| plug-in `libexec/corewait-zz` | `corewait zz a b` prints `plug a b`; `--help` lists it; `corewait nosuch` prints `FAIL usage` |
| `./check.sh` on this tree | ALL OK |
| `./check-live.sh desktop` | LIVE OK (chase mem, stream mem, fmachain dep, branchy branch) |
| `./check-live.sh flip` | LIVE OK, with a build of the probe through the newest NDK (29.0.14206865) |

## Known limits

- Fire TV Stick auto sizing: UNVERIFIED, the stick was absent. The rule is the same code as on the Z Flip4.
- Xiaomi: PENDING, the phone is not attached.
- Desktop `mem` at period 4000 is a compromise: chase over 16 MB got 1088 samples at the lowest of its runs, and
  branchy (1 MB, about the size of L2) read `mem` as its top cause in 1 of 14 runs at load average 19 to 25 (63 % against `branch`; another run read 47 % against 53 %). Period 5000 or
  6000 keeps branchy at `branch` (0 to 27 %) but chase over 16 MB drops under 1000 samples at high load.
- `duration_time` is a pass of its own, so a perf record runs the program one more time.
- The ranged disassembly takes the whole-file pass for a sampled address without a covering symbol and for a symbol
  whose range would end at the start of another executable section; a stripped library with samples there gains nothing.
- On a phone, `elapsed_us` is simpleperf's total test time (it includes the process start), so it is not the pure wall time.
- An auto sized recording has its own `CW_DIV`; `merge` of two of them needs the same explicit `CW_DIV` on both.

## README limits

- Desktop `mem` counts every fill past the local L2; branchy near L2 size can read `mem` under load (1 in 14 runs at load average 19 to 25).
- A run under 1000 cycles samples is sized automatically on perf devices and phones; Fire TV Stick: UNVERIFIED.
- `merge` refuses recordings of another binary or other periods; an auto sized recording needs an explicit `CW_DIV` to merge.
- Phone `elapsed_us` includes the process start (simpleperf total test time).
- Disassembly is by sampled symbol range; a stripped library with samples next to a section boundary takes the whole-file pass.
