# Contributing

Bug reports, fixes, new devices and new checks are welcome.

## Report a bug

Open an issue with the command you ran, the device, the output (a `FAIL ...` line is enough), your distribution
and kernel (`uname -r`), and the `perf` version. A small program that reproduces it helps most. If the bug is in
a recording, attach the OUT directory's `meta.txt` and `stat.tsv`; remove anything you do not want public.

Security problems go through private reporting instead, see [SECURITY.md](SECURITY.md).

## Send a change

1. Run `CW_NO_RECORD=1 ./check.sh` (the CPU-only gate: builds the analyzer, runs the frozen fixtures, mutants,
   bad input and register roles). It must end with `ALL OK`. Without `CW_NO_RECORD` it also records a probe on
   your machine, which needs perf counters.
2. A fix comes with a check in `check.sh` that fails without it. A new device comes with its row in the device
   table at the top of `corewait`, its counters and bandwidth in `docs/DEVICES.md`, and fixtures from
   `./check-live.sh DEV freeze` when you have the device.
3. A speed or memory claim comes with before and after numbers on the same input.
4. Update the docs the change touches: `README.md`, the usage header of `corewait`, `skills/corewait/SKILL.md`,
   `CHANGELOG.md`.

Keep pull requests to one concern and match the style of the file you edit. Sign off every commit
(`git commit -s`): the `Signed-off-by` line certifies the
[Developer Certificate of Origin](https://developercertificate.org/), and your work is licensed under the project's
license (see the license file in the repository root). Participation follows the
[Code of Conduct](CODE_OF_CONDUCT.md).
