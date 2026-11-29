# corewait design

corewait is two programs joined by four text files. A bash script talks to the profilers and the devices.
A Mojo analyzer reads the files and knows nothing about devices, so CI runs it on committed recordings.

## Layout

```
corewait            bash: device table, record, pick, merge, stat, bw, jit, build; hands show/diff/budget on
src/corewait.mojo   analyzer: show, diff, budget (built to build/corewait-an on first use)
src/gui.mojo        show --gui window (imkit), built to build/corewait-gui only when imkit is next to the repo
probes/             cwprobe.mojo (5 kernels) + kgen_shim.c (no Mojo runtime on a phone); cwprobe32.c, the
                    same five kernels in C for the 32-bit Fire TV Stick (Mojo has no ARM32 target)
fixtures/           committed recordings; fixtures/golden/ holds the frozen tables
check.sh            CPU-only gate on those fixtures
libexec/corewait-lines   `corewait lines`: show rows joined to llvm-symbolizer line info (OUT/lines.tsv); checks/lines.sh gates it
```

## Data flow

1. `record` runs the program under `perf record` (`simpleperf record` on phones) with four event roles:
   `cycles`, `mem`, `fe`, `br`. Each role has its own period.
2. The raw samples become `samples.tsv`: event, library, address, count in raw events.
3. A second run under `perf stat` gives the whole-run counters in `stat.tsv`: cycles, instructions, slots,
   frontend, backend, retiring. The `run:` line of `show` comes from here, not from the samples.
4. `llvm-objdump` output is cut to the functions that hold samples: `objdump.txt`.
5. The analyzer joins `samples.tsv` to `objdump.txt` by address. Each instruction row gets a cause.

## Cause rule

A sample lands a few instructions after the one that stalled. The cycles and memory events of a row move
back to the nearest preceding load, and branch-miss events to the nearest preceding branch, up to K rows
(`--k`, default 4; `--k 0` turns it off). Then, first match wins: `mem`, `branch`, `dep`, `fe`, `busy`. An
event counts for a row only with 10 samples and at least half as large a share of the event as of the
cycles. A row below that gets no cause from the event, and `show` warns when the selected cycles are under 200 samples.
`mem` also needs one memory event per 2500 cycles of the row: a miss waits at most about 500 cycles (DRAM), so fewer
events cannot explain a fifth of the row. The lowest frozen `mem` row has 2.0e-3 events per cycle (desktop chase, DRAM
fills); a 1 MB branch table at load 50 had 1.3e-4 (`fixtures/lcd/l2branchy`). A `nop` with a memory operand (loop
padding) is no load, so the skid rule never moves cycles onto it.

`dep` is a property of a loop, not of a row pair. A register is read where the stall shows, so "this row
reads what a row just before it wrote" is true of any code and says nothing about waiting. What stalls a core
is a chain of long-latency operations carried from one iteration to the next. The analyzer finds the loops
(a branch row whose target is at or before its own address, in the same function), takes the registers a body
reads before it writes and also writes (carried), and walks the body once per carried register with fixed latency classes:
int ALU, mov, lea, shift, logic 1; multiply 3; FP and FMA 4; divide and square root 15; a load whose address is on the
chain +4; a call clears every latency. A loop is latency-bound when its longest chain is at least 2 and above a quarter of
its body rows; every row whose innermost loop is latency-bound is `dep`, load rows included. Registers are compared by
canonical id (`rax`/`eax`/`ax`/`al`, `x0`/`w0`, `v0`/`q0`/`d0`/`s0`/`xmm0`/`ymm0`/`zmm0`). A form that reads its destination
(x86 two-operand, `vfmadd`, `vpdp*`, `vpmadd52*`, `vpternlog*`; AArch64 `fmla`, `mla`, `sdot`, `bsl`, `movk`, `ins` and kin) puts
the destination among its reads, which is how an accumulator becomes a carried register. What it misses is listed in the README
under Limits.

## Memory model

- `objdump.txt` is read in 8 MB chunks and an instruction line is cut to 4096 bytes. A Mojo kernel's branch
  row names the whole mangled symbol of its target, so one line can be 1.4 MB.
- `diff` aligns the rows of same-named functions by longest common subsequence. Up to 40M cells
  (`CW_ALIGN_CELLS`) it fills the full table. Above that it uses Hirschberg's divide and conquer, with
  memory linear in the rows. `check.sh` forces both paths on the same pairs and requires equal output.
- Gate figures: 1M sample rows in `show` take 0.12 s and 42 MB. A 7000 x 7000 row `diff` with 1.4 MB symbol
  lines takes 0.28 s and 18 MB.

## Choices

- **Text files as the interface.** A recording can be copied, diffed, committed and read by hand. The
  analyzer runs on one machine while the device is on another.
- **Registers masked in `diff`.** A rebuild often renames registers. Masking them keeps the rows aligned, so
  a delta shows a change in the code.
- **One period per event role.** `CW_DIV` shortens all periods for a short kernel; `merge` adds runs.
- **Short runs are sized by `record`.** Under 1000 cycles samples one divisor goes through the same `CW_DIV` path,
  and when 20 kHz cannot reach 1000 the command repeats in one profiler session. Sizing is on cycles samples only: a
  per-role period would fire on every 0.5 s probe. Every counter in `stat.tsv` is a total over `runs`, so `merge`
  (which refuses other binaries and other periods) and auto repeats write the same field and the analyzer divides once.
- **`mem` on the desktop counts every fill past the local L2** (raw event 0x44, umask 0xfe), not DRAM fills only: a miss
  stream that fits the 96 MB L3 has no DRAM fills and read `dep`. The cost is a larger count on kernels near L2 size
  (branchy), so the period is a compromise (4000: chase over 16 MB gets over 1000 samples, branchy stays `branch`).
- **Only the sampled symbols are disassembled.** `llvm-nm` gives the symbol ranges that hold samples and the
  disassembler runs on those ranges; the same block filter keeps the output equal to the whole-file pass
  (`CW_OBJDUMP=full`, the oracle in `checks/record.sh`). A sampled address with no covering symbol takes the whole pass.
- **Plug-ins are files.** An unknown command runs `libexec/corewait-CMD`, and `--help` lists its `# corewait` comment
  lines, so a new mode needs no edit of the driver.
- **User-space events only (`:u`).** Kernel samples and system-wide counters need root on the phones, so each
  command profiles a program it starts, or a `--pid` it is given.
- **One runner per phone.** `record` and `bw` hold a lock file for the whole command.
- **`jit` reuses the library path.** A JIT buffer has no ELF symbols, so `jit` cuts the samples that lie in the
  dumped buffer, labels them from the JIT's own dump and writes the same four files; `show` needs no new code.
- **A C probe for 32-bit ARM.** The stick has a 32-bit userland, so no aarch64 probe runs. The C twin has the
  same kernels, names and output line, so every later step is the same as for a phone.

## Rejected

- **Reading `objdump.txt` whole.** A 1.1 GB file made `diff` take 36 s and 5.7 GB, and then refuse.
  Chunked reading and the line cap give 4.5 s and 59 MB.
- **`dep` from a 3-row register window.** Any row that used a result computed a row or two before read `dep`: a popcnt
  loop at ipc 4.57 was `dep` 99.9 %, while a scalar FP sum at ipc 0.46 read `busy` 87.7 %. A loop-carried latency chain
  separates the two.
- **A cause from the sampled row alone.** A sample lands after the load, so the load row looks innocent.
  The skid rule moves the cycles back to the load.
