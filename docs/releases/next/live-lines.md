# Live gate on every device, busy probe, source lines

## Added

- `probes/cwprobe.mojo` and `probes/cwprobe32.c`: the fifth kernel `busy` (`busy_k`): four independent integer sums over a 4 KB table,
  no chain above one cycle. Usage strings name five kernels.
- `./check-live.sh all`: one result line per device (`LIVE OK`, `PENDING DEV: not attached, nothing checked`, `FAIL step`),
  `.work/live-all.txt`, exit 1 only on a `FAIL`.
- `CW_LIVE_PROBES` (default all five; the `bw` check runs only with `stream`) and `CW_LIVE_PLAN=1` (what would be rebuilt and run,
  no device touched).
- `corewait lines OUT [--top N] [--fn SYMBOL] [--k K] [--file SRC]` (`libexec/corewait-lines`): hot source lines, inlined functions,
  annotated listing, from the `show` table and `llvm-symbolizer`; `OUT/lines.tsv` is the cache. `checks/lines.sh`,
  `fixtures/lines/`.

## Changed

- `check-live.sh` usage lists all six devices; `want` gains `busy=busy`.
- The probe is rebuilt when its own sources are newer: `probes/cwprobe32.c` for `firestick`, `probes/cwprobe.mojo` and
  `probes/kgen_shim.c` for the rest.
- `freeze` writes a `meta.txt` with `hostbin` and `command` relative to the repo (no host path).

## Fixed

- A changed `probes/cwprobe32.c` never rebuilt the stick probe.
- `./check-live.sh all` answered `FAIL attached: all is not configured`.
- `check-live.sh DEV freeze` froze the absolute host path.

## Verified (2026-11-29, desktop load average 20 to 30)

| check | result |
|---|---|
| `./check-live.sh` usage lists firestick | pass (HEAD: five devices) |
| `./check-live.sh all` | six lines; xiaomi and firestick PENDING; with the default five probes rc 1 (see Known limits) |
| `touch probes/cwprobe32.c; CW_LIVE_PLAN=1 ./check-live.sh firestick` | `rebuild build/cwprobe-firestick (probes/cwprobe32.c newer)` |
| busy_k ipc >= 2.0 (`show --fn busy_k --causes`) | desktop 3.3 to 4.9, laptop 4.1, flip 4.8, oneplus 3.6 |
| freeze: no host path in `meta.txt`, `hostbin build/cwprobe-desktop` | pass (HEAD: absolute path) |
| `CW_LIVE_PROBES="chase stream fmachain branchy"` | desktop, laptop, flip LIVE OK; oneplus FAIL chase (below) |
| `bash checks/lines.sh` | a to f ok (f live, 2.8 s); `CW_NO_RECORD=1`: a to e ok, f skip |
| `CW_NO_RECORD=1 ./check.sh` | ALL OK |

## Known limits

- **UNVERIFIED: xiaomi and firestick.** Both are absent: their live checks print PENDING and only `CW_LIVE_PLAN=1` ran. The stick's
  `busy` twin (`probes/cwprobe32.c`) was compiled with the NDK, not run.
- **busy_k reads dep with the analyzer of this branch** on the desktop (68 to 70 %) and the laptop (72 to 74 %), and busy on the flip (69 %) and the
  oneplus (77 %). The five-probe gate (`./check-live.sh all`) therefore fails `busy` on desktop and laptop until the analyzer rule
  (the `dep` rule gives dep to a non-load row that reads a register written just before) changes; that is its fail-before.
  ```
  $ CW_LIVE_PROBES=busy ./check-live.sh desktop
  FAIL busy: top cause of busy_k is dep, want busy (.work/live-desktop/busy/causes.txt)
  ```
- **oneplus chase reads dep, not mem** (8 of 8 runs on 2026-11-29, also with the unchanged probe of main built by hand; one pass at 00:56):
  ```
  $ CW_LIVE_PROBES=chase ./check-live.sh oneplus
  FAIL chase: top cause of chase_k is dep, want mem (.work/live-oneplus/chase/causes.txt)
  $ ./corewait show .work/live-oneplus/chase --top 1
      804c 100.0%    590000000     7000000         0         0  dep    subs x2, x2, #0x1
  ```
  The sample lands on the `subs` after the `ldr x1, [x0, x1, lsl #3]` (8048) and the row holds the memory events: a skid or
  cause-rule question for the analyzer, not read here. `fixtures/oneplus-chase` has the sample on the load.
- A desktop `check-live` run failed once with `FAIL record: perf record: ` (empty tail) and once with `FAIL bw: bw 1t 24.9 GB/s vs stream
  probe 13.4 GB/s` under load average 23 to 27; the reruns were LIVE OK. Timings are not gated.
- The first `busy` version used `pop_count`: Mojo lowered it to the SVE `cnt z.d` on the cortex-x2 target and the Flip died with
  `Illegal instruction`. The probe is scalar (volatile loads, four different ops) so no phone needs a vector extension.
- `lines`: not measured on a laptop, phone or stick record. `./corewait lines` works once the driver dispatches to
  `libexec/corewait-*`; before that, `libexec/corewait-lines OUT` (checks/lines.sh picks the form).
- Stale after this package, outside its owned sections: README block (`chase | stream | fmachain | branchy`, `check-live.sh DEV [freeze]`
  "four probes"), `docs/api.md` build section ("`chase`, `stream`, `fmachain` or `branchy`"), `docs/design.md` ("4 kernels").

README limits
- `corewait lines` needs line tables in the binary (`cc -g`, `mojo build -g1`); without them it fails with `FAIL lines: no line info`.
- The binary of the record must be the recorded one (sha256) until `OUT/lines.tsv` exists.
- A row moved by the skid rule reports the line of the load it moved to.
- Inlined frames are as good as the DWARF: line 0 (compiler-made code) stays `file:0`; a `-g1` Mojo build has no column.
- `lines` is measured on the desktop only.
- The Fire TV Stick and Xiaomi live checks are UNVERIFIED (absent).
