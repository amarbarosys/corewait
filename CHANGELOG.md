# Changelog

All notable changes to corewait. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow
[Semantic Versioning](https://semver.org/). Full notes per release in `docs/releases/`.

## [v1.3.0](docs/releases/v1.3.0.md) - 2026-11-29

### Added
- `corewait lines OUT`: cycles and cause per source line and per inlined function, `--file SRC` annotated listing (`libexec/corewait-lines`).
- Plug-in dispatch: `corewait CMD` runs `libexec/corewait-CMD`, listed by `--help`.
- Automatic sizing of a run under 1000 cycles samples (`auto: CW_DIV=N, R runs`; `CW_AUTO=0` turns it off).
- `stat.tsv` `elapsed_us` (wall time) and `runs` (counters are totals over `runs`).
- Fifth probe `busy`; `./check-live.sh all`, `CW_LIVE_PROBES`, `CW_LIVE_PLAN=1`; `fixtures/desktop-busy`, `fixtures/laptop-busy`.
- `WARN` lines for a too small sample and for `--hashes` without energy; a `note:` when the RAPL file is not readable.

### Changed
- `dep` is a latency-bound loop-carried chain: `dep` and `busy` were inverted (popcnt loop at ipc 4.57 read `dep` 99.9 %).
  `dep` budgets may move.
- `mem` needs one memory event per 2500 cycles of the row.
- Desktop `mem` counts every fill past the local L2 (a chase that fits L3 read `dep` 100 %, now `mem`).
- `sol:` over the wall time per run; mJ/hash with 3 decimals; `fn` table hottest first, cut at `--top`; `diff` ignores clone suffixes.
- Disassembly covers only the sampled symbols (libLLVM.so 31.9 s to 4.5 s).

### Fixed
- Strict command line: `FAIL usage:` instead of a stack trace, an ignored option or a silent exit 0.
- `merge` refuses recordings of another binary or other periods.
- A padding `nop` with a memory operand took the skid cycles of the rows after it.
- The stick probe rebuilt only on a Mojo change; `check-live.sh all` failed; `freeze` kept host paths; the NDK was checked after the Mojo build.

## [v1.2.0](docs/releases/v1.2.0.md) - 2026-11-28

### Added
- `firestick` device: Fire TV Stick 4K (4x Cortex-A55, 32-bit userland) over adb with simpleperf, a 32-bit probe
  (`probes/cwprobe32.c`), `CW_FIRESTICK_ADB`, and its bandwidth row in `docs/DEVICES.md`.
- `skills/corewait/SKILL.md`: the agent skill ships in the repo.
- `NOTICE`, `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`.
- `version` and `license` in `pixi.toml`.

### Changed
- The licence is Apache-2.0 (`LICENSE`, `NOTICE`); the stale PolyForm Noncommercial files are gone.
- `corewait --help` lists every `show` flag (`--top`, `--causes`, `--fn`, `--k`, `--bytes/--bw`, `--hashes`, `--gui`),
  `diff --top`, `budget`, and the unknown-command error names `jit`, `merge` and `stat`.
- README documents `jit`, `--hashes` (RAPL energy) and the device variables.
- Library paths point at the mojo-libs monorepo.

### Fixed
- `-h` / `--help` prints the usage instead of an unbound-variable crash, at the top level and after a subcommand.
- Fixture `meta.txt` files no longer carry host paths, a LAN address, a phone serial or a pane id.

## [1.1.0](docs/releases/v1.1.0.md) - 2026-11-17

### Added
- `show --gui` window as its own binary (`build/corewait-gui`, built only when mojo-imkit is next to the repo); the CLI
  needs no imkit.
- `show` names the HSA signal-wait spin of a GPU program's host thread.
- RAPL package energy over the sampled run: `show` prints J, W and mJ/hash.
- Own app icon and launcher entry.

### Fixed
- The iTools symlink is resolved before `build/` and `pixi.toml` are located; the `--gui` hottest rows clip inside their panel.

## [1.0.0](docs/releases/v1.0.0.md) - 2026-11-07

### Changed
- Moved to the amarbarosys GitHub account; history squashed. Includes `jit OUT DUMP.txt [NAME]` for dumped JIT buffers and
  `bw` cleaning up its stream waiters when interrupted.

## Earlier releases

- v0.2.1 (2026-11-03): dep for x86 RMW and NEON chains, loud bad input, quoted args
- v0.2.0 (2026-11-02): python hosts: --dso, --pid, --no-stat, pick, dsos.tsv
- v0.1.1 (2026-10-30): all phone fixtures on one sampling setup
- v0.1.0 (2026-10-30): first release: five devices pass live, register-masked diff, parser and cause fixes
