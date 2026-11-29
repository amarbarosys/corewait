# corewait rules

What broke -> the rule that keeps it from breaking again.

- Builders in another repo turned off commit signing and left 29 commits unsigned (2026-11-28) -> every commit is
  signed (`git commit -S`); before a tag, `git verify-commit` passes on every commit in `origin/main..main`.
- The GUI shipped in its own palette (2026-11-28) -> every window or page corewait draws uses the amarbaro tokens
  (amarbaroHQ/brand/tokens.css: background 080B10, olive 9DAE51, JetBrains Mono); screenshots come from `IMKIT_SHOT`
  only, and a new screenshot shows at least as much as the one it replaces.
- The v1.3.0 merge gate built the probe through gpu-wait and waited more than 20 minutes behind another session's
  24 GB job (2026-11-29) -> a gate step that is queued behind a foreign GPU job is reported PENDING with the job id,
  and the CPU gates (`CW_NO_RECORD=1 ./check.sh`, `ci-local .`) run meanwhile.
