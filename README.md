# corewait

<!-- badges -->
[![check](https://github.com/amarbarosys/corewait/actions/workflows/check.yml/badge.svg?branch=main)](https://github.com/amarbarosys/corewait/actions/workflows/check.yml) [![latest release](https://img.shields.io/github/v/release/amarbarosys/corewait)](https://github.com/amarbarosys/corewait/releases/latest) [![license](https://img.shields.io/github/license/amarbarosys/corewait)](https://github.com/amarbarosys/corewait/blob/main/LICENSE) [![checks](https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/amarbarosys/corewait/badges/checks.json)](https://github.com/amarbarosys/corewait/actions/workflows/check.yml)
<!-- /badges -->

Per-instruction CPU stall profiler for desktop, laptop and phones: hardware-counter samples joined to the disassembly,
with a cause on every row. Devices and counters: `docs/DEVICES.md`.

![corewait show --gui on the pointer-chase fixture: run line, cause shares, hottest rows](docs/img/gui.png)

## Capabilities

| Capability | Command | Platform |
|---|---|---|
| Record a program under the profiler | `corewait record desktop OUT -- ./bin` | x86-64 Linux with `perf` (Zen 4 desktop, Skylake laptop over ssh); `stat.tsv` has the wall time (`elapsed_us`) |
| Record a phone, no root | `corewait record flip OUT -- ./bin` | Android arm64 over adb with simpleperf: Z Flip4 (Cortex-X2/A710/A510), Xiaomi (Oryon), OnePlus (A76) |
| Record a Fire TV Stick | `corewait record firestick OUT -- ./bin` | Fire TV Stick 4K 2nd gen, 32-bit ARM (Cortex-A55), adb |
| Cross-build the probe for a device | `corewait build flip` | host to the device ISA, no Mojo runtime on the device; the NDK from `CW_NDK`, `ANDROID_NDK_HOME` or the newest under `/opt/android-sdk/ndk`, checked first |
| Profile a Python or server process | `corewait record desktop OUT --dso auto -- python job.py` | x86-64 Linux; `--pid PID` samples a running process; only the sampled symbols are disassembled |
| Size a short kernel automatically | `corewait record desktop OUT -- ./short` (prints `auto: CW_DIV=N, R runs`) | perf devices and phones; under 1000 cycles samples; `CW_AUTO=0` or an explicit `CW_DIV` turns it off; Fire TV Stick UNVERIFIED |
| Add a command as a plug-in | `corewait NAME ARGS` runs `libexec/corewait-NAME` | any; `--help` lists the plug-in's `# corewait NAME` comment lines |
| Read the cause of every row | `corewait show OUT` | any recording |
| Cause table only | `corewait show OUT --causes` | any recording |
| Show the window | `corewait show OUT --gui` | Linux desktop, needs mojo-imkit next to this repo |
| Package energy per hash | `corewait show OUT --hashes N` | local x86-64 Linux `perf` record, RAPL powercap |
| Speed of light vs memory bandwidth | `corewait bw desktop` | all devices; then `show OUT --bytes B --bw GBPS` |
| Compare two recordings | `corewait diff OUT_A OUT_B` | any two recordings of one binary |
| Budget gate for CI | `corewait budget OUT FILE` | any recording; exit 1 on a breach |
| Add repeated recordings of one binary | `corewait merge OUT DIR...` | any recordings of one binary and one set of periods (else `FAIL merge`); `CW_DIV=20` for a 40 ms kernel; `runs` summed |
| Samples inside a dumped JIT buffer | `corewait jit OUT DUMP.txt` | x86-64 Linux, `RANDOMX_JITDUMP` style dump |

Detail: [`docs/api.md`](docs/api.md) for every flag, [`docs/DEVICES.md`](docs/DEVICES.md) for devices and counters.

```
corewait build DEV                            build/cwprobe-DEV: the probe cross-compiled for the device (no Mojo runtime on it)
corewait record DEV OUT [--dso LIB|auto] [--no-stat] [--pid PID] -- [K=V ...] BINARY [ARGS...]   samples.tsv + stat.tsv + objdump.txt + meta.txt in OUT
                                              --dso: report one loaded library of a host process such as python (auto, or a script BINARY: the one with the most cycles);
                                              dsos.tsv ranks all of them. --no-stat: no second run. --pid: sample a running server for as long as BINARY (`sleep 60`) runs
corewait pick OUT LIB|auto                    report another library of OUT/perf.data without a new run
corewait show OUT [BINARY] [--top N] [--causes] [--fn SYMBOL] [--k K] [--bytes B --bw GBPS] [--hashes N] [--gui]
                                              one row per instruction: cycles, mem/fe/br events, cause, text;
                                              --hashes N: with a local perf record, the RAPL package energy line (J, W, mJ/hash for N hashes)
                                              --bytes/--bw add a speed-of-light line: achieved GB/s over the device bw (docs/DEVICES.md)
                                              --gui: the same tables in a window (picture above), build/corewait-gui (imkit), built
                                              only when mojo-libs/libs/imkit is checked out next to this repo; the CLI never needs it
corewait diff OUT_A OUT_B [--top N]           per-row cycle delta, rows of same-named functions aligned by LCS on the text with register names masked, any size
                                              (O(nm) table up to 40M cells, then Hirschberg: memory linear in the rows; CW_ALIGN_CELLS moves the switch)
corewait budget OUT FILE                      FILE lines "fn cause max-percent"; exit 1 on a breach (a CI gate for kernels)
corewait jit OUT DUMP.txt [NAME]              OUT/NAME/ (default jit): the samples inside a dumped JIT code buffer (RANDOMX_JITDUMP), one function per label;
                                              then `corewait show OUT/NAME`
corewait merge OUT DIR...                     add repeated recordings of one binary (CW_DIV=20 shortens the sampling periods for a 40 ms kernel)
corewait stat DEV OUT                         OUT/stat.tsv again from OUT/stat.raw (an event the CPU did not count is left out)
corewait bw DEV                               sequential-read GB/s with 1, 2, 4 and all concurrent stream probes
probes/cwprobe.mojo                           chase | stream | fmachain | branchy, ~0.5 s each, one dominant cause
check.sh                                      CPU-only gate: build, record smoke, golden fixtures, mutant, 1M-row speed, bad input, register roles
check-live.sh DEV [freeze]                    records the four probes on a device, checks each top cause and bw vs stream
```

Devices (`desktop laptop xiaomi flip oneplus firestick`) are one table at the top of `corewait`; the remote ones need `CW_LAPTOP_SSH` or
`CW_XIAOMI_ADB`, `CW_FLIP_ADB`, `CW_ONEPLUS_ADB`, `CW_FIRESTICK_ADB` (environment, or `~/.config/corewait/devices.env`). The Fire TV Stick is a
32-bit ARM userland: its probe is `probes/cwprobe32.c`. A phone is locked through
`$CW_LOCK_DIR/phone-SERIAL.lock` (default `~/.cache/corewait`), taken by `record` and `bw`; the laptop is used only in
`~/corewait`. `fixtures/DEV-PROBE/` holds committed recordings and `fixtures/golden/` the frozen tables (`FREEZE=1
./check.sh` rewrites them, `./check-live.sh DEV freeze` re-records a device).

ComfyUI or any Python job: `corewait record desktop OUT --no-stat -- .venv/bin/python job.py`, or `--pid SERVER -- sleep 60` while a
prompt runs. Under `gpu-wait` pass flags, not env: `gpu-wait run --room cpu -- corewait ...`. Read `dsos.tsv` first. A BLAS or OpenMP pool
spins while idle and tops it with no real work (one spin loop of `blas_thread_server` held 30 % of a cKDTree run): set
`OPENBLAS_NUM_THREADS=1` or `OMP_WAIT_POLICY=passive` as K=V, or `pick` the library you care about. Only the symbols that hold samples are disassembled: a `record --no-stat --dso` of libLLVM.so (172 MB)
took 3.6 s, and 30.7 s with `CW_OBJDUMP=full`, the whole-file pass (7800X3D, load average 33).

How a row gets its cause (`src/corewait.mojo`, header): a sample lands a few instructions after what stalled, so the
cycles and memory (branch-miss) events of a row go to the nearest preceding load (branch), up to K rows back (`--k 0`
turns that off). Then, first match: `mem`, `branch`, `dep`, `fe`, `busy`. An event counts for a row only with 10 samples
of it and at least half as large a share of the event as of the cycles. `dep` is a non-load row that reads its own destination: a source
named like the destination (`fmla v0.4s, v0.4s, v3.4s`), or an x86 two-operand form (`add rax, rcx`, `inc rax`, `vfmadd231`); a zero idiom
(`xor eax, eax`) is not. The `run:` line comes from the whole-run
`stat.tsv`, not from the samples.

An `objdump.txt` is read in 8 MB chunks and an instruction line is cut to 4096 bytes: llvm-objdump prints a branch target's whole
mangled symbol, so a Mojo kernel's file holds 1.4 MB lines (the kinestride `smooth` recording: 1.1 GB, 14,601 lines). `diff` of two
of them: 4.5 s and 59 MB, was 36 s and 5.7 GB and then a refusal.

Mojo binaries work with no fix. On Gonzales `build-amd/gonzales` (72 MB text) the CPU phases of the bathroom scene
(`--gpu --spp 1 --resolution 64x64`, measured 2026-11-16) resolve to named functions, and two records agree on the top 5:
`bvh::_bvh_split` 50.2 % and 54.0 %, `host_textures::_load_host_texture` 27.8 % and 25.0 %, then `build_bvh2_node`,
`pbrt_parser::finalize_scene`, `__init__::main` (merged: 52.0 % and 26.5 %). `record` took 3.8 s at 566 MB peak RSS (21 MB
objdump), `show` 0.19 s at 70 MB, `merge` 2.3 s at 55 MB. `show --top N` prints the `fn` table and the instruction rows;
`--causes` prints only the cause table. Under `gpu-wait` pass the full path of ROCm tools (`/opt/rocm/bin` is not on the
job's PATH) and `--mem 8`.

## Docs

- [`docs/api.md`](docs/api.md): every subcommand and flag, exit codes, output files, environment variables.
- [`docs/design.md`](docs/design.md): layout, data flow, memory model, what was rejected.
- [`docs/DEVICES.md`](docs/DEVICES.md): devices, counters and measured bandwidth.

## For coding agents

[`skills/corewait/SKILL.md`](skills/corewait/SKILL.md) teaches an agent the loop: record, read the cause
mix, narrow to one function, change one thing, record again, `diff`, then lock it with `budget`. It gives
the five commands that cover most work, a table of what to do for each cause, and the mistakes that cost
a turn (skid, the sample noise floor, short kernels, Python hosts, phones). Copy or symlink the folder into
the agent's skills directory (for Claude Code: `$HOME/.claude/skills/corewait` or a project's
`.claude/skills/corewait`).

## License

Apache-2.0, see [LICENSE](LICENSE) and [NOTICE](NOTICE). Copyright 2026 AMARBARO · amarbaro.org
labs.
