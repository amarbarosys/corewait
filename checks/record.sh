#!/usr/bin/env bash
# The record driver (./corewait): desktop mem event, elapsed time, merge guard, ranged disassembly, auto sizing, NDK, RAPL note, plug-ins.
# Usage: bash checks/record.sh      (CW_NO_RECORD=1: only the steps that need no perf counters; CW_SLOW=1: also the libLLVM oracle, about 60 s)
# Every step runs and prints ok / skip / "FAIL step: reason"; the exit code is 1 when any step failed.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .work
rc=0
bad() { echo "FAIL $1: $2"; rc=1; }
# step NAME FN: FN prints a reason and returns 1 on failure, or prints a detail and returns 0
step() { local m; if m=$("$2" 2>&1); then echo "ok $1${m:+: $m}"; else bad "$1" "$m"; fi; }
live() { if [ -n "${CW_NO_RECORD:-}" ]; then echo "skip $1: CW_NO_RECORD=1"; else step "$@"; fi; }
probe=build/cwprobe-desktop
# the PMU is shared: another profiler session on the box can make one perf record fail, so retry once
rec() { { ./corewait record "$@" 2> .work/rec.err && cat .work/rec.err >&2; } || { sleep 3; ./corewait record "$@"; }; }
# the cause table of function FN in OUT: "cause cycles share" lines
causes() { ./corewait show "$1" --causes --fn "$2" | gawk '$1 ~ /^(mem|fe|dep|branch|busy)$/'; }
top_of() { causes "$1" "$2" | gawk '$3 + 0 > best { best = $3 + 0; got = $1 } END { print got }'; }
share_of() { causes "$1" "$2" | gawk -v c="$3" '$1 == c { print $3 + 0 }'; }
# raw count of a role in OUT/samples.tsv over its period in OUT/stat.tsv = samples
samples_of() { gawk -F'\t' -v r="$2" 'FNR == NR { if ($1 == "p_" r) p = $2; next } $1 == r { c += $4 } END { printf "%d\n", (p > 0 ? c / p : 0) }' "$1/stat.tsv" "$1/samples.tsv"; }
[ -n "${CW_NO_RECORD:-}" ] || [ -x $probe ] || { bad build "$probe missing (./check.sh builds it)"; exit 1; }

# A. mem counts every fill past the local L2, so a miss stream that fits the 96 MB L3 still reads mem
mem_n() {  # MB
    rm -rf .work/ck-mem$1; rec desktop .work/ck-mem$1 -- $probe chase --n "$1" > /dev/null || return 1
    local m s; m=$(share_of .work/ck-mem$1 chase_k mem); s=$(samples_of .work/ck-mem$1 mem)
    [ "${m%.*}" -ge 80 ] || { echo "chase --n $1: mem $m% (dep $(share_of .work/ck-mem$1 chase_k dep)%), $s mem samples"; return 1; }
    [ "$s" -ge 1000 ] || { echo "chase --n $1: only $s mem samples"; return 1; }
    echo "chase --n $1: mem $m%, $s mem samples"
}
mem16() { mem_n 16; }
mem4() { mem_n 4; }
# the probes of 0.5 s keep their top cause with the new event (branchy is 1 MB, about the size of L2)
keep_causes() {
    local k want=(chase:mem stream:mem fmachain:dep branchy:branch) got o=""
    for k in "${want[@]}"; do
        rm -rf .work/ck-k-${k%:*}; rec desktop .work/ck-k-${k%:*} -- $probe "${k%:*}" > /dev/null || return 1
        got=$(top_of .work/ck-k-${k%:*} "${k%:*}_k"); o="$o ${k%:*}=$got"
        [ "$got" = "${k#*:}" ] || { echo "${k%:*} reads $got, want ${k#*:}"; return 1; }
    done
    echo "top causes:$o"
}
# B. stat.tsv has the wall time; time_us is task-clock summed over threads
elapsed() {
    rm -rf .work/ck-thr
    rec desktop .work/ck-thr --dso auto -- bash -c "$probe stream >/dev/null & $probe stream >/dev/null; wait" > /dev/null || return 1
    gawk -F'\t' '$1 == "time_us" { t = $2 } $1 == "elapsed_us" { e = $2 } END { if (!(e > 0)) { print "no elapsed_us in stat.tsv"; exit 1 }
        if (!(t / e > 1.7)) { print "time_us/elapsed_us = " t / e " for two threads"; exit 1 } print "time_us/elapsed_us = " t / e }' .work/ck-thr/stat.tsv
}
# C. merge refuses different binaries and different periods, writes runs, sums elapsed_us
merge_guard() {
    local out
    out=$(./corewait merge .work/ck-mx fixtures/desktop-chase fixtures/laptop-chase 2>&1) && { echo "merge of two binaries passed"; return 1; }
    [[ $out == 'FAIL merge:'*sha256* ]] || { echo "no FAIL merge sha256 line: $(head -2 <<<"$out")"; return 1; }
    [[ $out == *fixtures/desktop-chase* && $out == *fixtures/laptop-chase* ]] || { echo "the FAIL line names no directory: $out"; return 1; }
    rm -rf .work/ck-p; cp -r fixtures/desktop-chase .work/ck-p; sed -i 's/^p_cycles\t1000000$/p_cycles\t500000/' .work/ck-p/stat.tsv
    out=$(./corewait merge .work/ck-mx fixtures/desktop-chase .work/ck-p 2>&1) && { echo "merge of two periods passed"; return 1; }
    [[ $out == 'FAIL merge:'*p_cycles*CW_DIV* ]] || { echo "no FAIL merge p_cycles line: $(head -2 <<<"$out")"; return 1; }
    echo "refuses a sha256 and a p_cycles difference"
}
merge_runs() {
    rm -rf .work/ck-m1 .work/ck-m2 .work/ck-mm .work/ck-m3
    for i in 1 2; do rec desktop .work/ck-m$i -- $probe chase > /dev/null || return 1; done
    ./corewait merge .work/ck-mm .work/ck-m1 .work/ck-m2 || return 1
    grep -qx $'runs\t2' .work/ck-mm/stat.tsv || { echo "stat.tsv has no 'runs 2'"; return 1; }
    ./corewait merge .work/ck-m3 .work/ck-mm .work/ck-m1 || return 1
    grep -qx $'runs\t3' .work/ck-m3/stat.tsv || { echo "a merge of a merge has no 'runs 3'"; return 1; }
    gawk -F'\t' 'FNR == NR { if ($1 == "elapsed_us") a = $2; next } $1 == "elapsed_us" { b += $2 } END { exit !(a > 0 && a == b) }' \
        .work/ck-mm/stat.tsv .work/ck-m1/stat.tsv .work/ck-m2/stat.tsv || { echo "elapsed_us is not the sum of the inputs"; return 1; }
    echo "runs 2, then 3; elapsed_us summed"
}
# D/E. a 1.3 ms branch kernel is sized automatically; a 0.5 s probe is not
auto_short() {
    cc -O2 -o .work/short checks/short.c
    rm -rf .work/ck-short; local o; o=$(rec desktop .work/ck-short -- .work/short 200000) || return 1
    grep -q '^auto: ' <<<"$o" || { echo "no auto: line"; return 1; }
    local top; top=$(top_of .work/ck-short short_k); [ "$top" = branch ] || { echo "short_k reads $top ($(causes .work/ck-short short_k | tr -s ' ' | tr '\n' ';'))"; return 1; }
    echo "$(grep '^auto: ' <<<"$o"), top cause $top"
}
auto_off() {  # the same run with auto sizing off must not reach branch: the check above is not vacuous
    cc -O2 -o .work/short checks/short.c
    rm -rf .work/ck-short0; CW_AUTO=0 rec desktop .work/ck-short0 -- .work/short 200000 > /dev/null || return 1
    local top; top=$(top_of .work/ck-short0 short_k 2>/dev/null || true)
    [ "$top" != branch ] || { echo "CW_AUTO=0 still reads branch: the short kernel needs no sizing here"; return 1; }
    echo "CW_AUTO=0 reads ${top:-no samples in short_k}"
}
auto_none() {
    rm -rf .work/ck-chase; local o; o=$(rec desktop .work/ck-chase -- $probe chase) || return 1
    grep -qx $'p_cycles\t1000000' .work/ck-chase/stat.tsv || { echo "p_cycles is not 1000000"; return 1; }
    ! grep -q '^auto: ' <<<"$o" || { echo "a 0.5 s probe was auto sized: $(grep '^auto: ' <<<"$o")"; return 1; }
    ! grep -q '^runs' .work/ck-chase/stat.tsv || { echo "stat.tsv has a runs line without repeats"; return 1; }
    echo "unchanged: p_cycles 1000000, no auto line"
}
auto_warn() {  # --no-stat never runs the program again
    cc -O2 -o .work/short checks/short.c
    rm -rf .work/ck-warn; local o; o=$(rec desktop .work/ck-warn --no-stat -- .work/short 200000 2>&1) || return 1
    grep -q '^WARN record: [0-9]* cycles samples, try CW_DIV=[0-9]*$' <<<"$o" || { echo "no WARN line: $o"; return 1; }
    ! grep -q '^auto: ' <<<"$o" || { echo "--no-stat auto sized"; return 1; }
    grep '^WARN' <<<"$o"
}
# F. fast disassembly equals the whole-file pass byte for byte and is faster
secs() { local t; t=$( { /usr/bin/time -f %e "$@" > /dev/null; } 2>&1 ) || return 1; echo "$t"; }
same_dump() {  # OUT LIB: the full pass is the oracle; prints "fast-secs full-secs"
    local out=$1 lib=$2 tf tq sh=$PWD/.work/shim nf nr   # the shim logs every llvm-objdump and objdump call: the ranged pass passes --start-address, the full pass does not
    mkdir -p "$sh"; for t in llvm-objdump objdump; do printf '#!/bin/sh\necho "$@" >> "$CW_SHIM_LOG"\nexec %s "$@"\n' "$(command -v $t)" > "$sh/$t"; chmod +x "$sh/$t"; done
    rm -f .work/shim.full .work/shim.fast
    tf=$(PATH=$sh:$PATH CW_SHIM_LOG=$PWD/.work/shim.full CW_OBJDUMP=full secs ./corewait pick "$out" "$lib") || return 1; cp "$out/objdump.txt" .work/full.txt
    tq=$(PATH=$sh:$PATH CW_SHIM_LOG=$PWD/.work/shim.fast secs ./corewait pick "$out" "$lib") || return 1
    nf=$(grep -c -v -e --start-address .work/shim.full || true); nr=$(grep -c -e --start-address .work/shim.fast || true)
    [ "$nf" -ge 1 ] || { echo "CW_OBJDUMP=full made no whole-file disassembler call"; return 1; }
    if [ -n "${CW_WANT_RANGED:-}" ]; then   # a stripped library with samples past its last export takes the whole-file pass: only the probe is held to the ranged path
        [ "$nr" -ge 1 ] || { echo "$lib: the pick made no ranged disassembler call"; return 1; }
        ! grep -q -v -e --start-address .work/shim.fast || { echo "$lib: the pick also made a whole-file disassembler call: $(grep -v -e --start-address .work/shim.fast | head -1)"; return 1; }
    fi
    cmp -s "$out/objdump.txt" .work/full.txt || { echo "$lib: ranged objdump.txt differs from the full pass ($(wc -c < "$out/objdump.txt") vs $(wc -c < .work/full.txt) bytes)"; return 1; }
    echo "$tq $tf"
}
dump_py() {
    cat > .work/host.py <<'PY'
#!/usr/bin/env python3
import hashlib, sys, time
end = time.time() + float(sys.argv[1])
while time.time() < end: hashlib.sha256(b"x" * 65536).digest()
PY
    chmod +x .work/host.py
    rm -rf .work/ck-py; rec desktop .work/ck-py --dso auto --no-stat -- .work/host.py 1 > /dev/null || return 1
    local lib; lib=$(gawk -F'\t' '$3 ~ /libpython/ { print $3; exit }' .work/ck-py/dsos.tsv)
    [ -n "$lib" ] || { echo "no libpython in dsos.tsv"; return 1; }
    local r; r=$(same_dump .work/ck-py "$lib") || { echo "$r"; return 1; }
    gawk -v r="$r" 'BEGIN { split(r, a, " "); print "libpython pick " a[1] " s, full " a[2] " s, same bytes" }'
}
dump_probe() {
    rm -rf .work/ck-dp; rec desktop .work/ck-dp -- $probe chase > /dev/null || return 1
    local r; r=$(CW_WANT_RANGED=1 same_dump .work/ck-dp "$probe") || { echo "$r"; return 1; }
    echo "cwprobe pick ${r% *} s, full ${r#* } s, same bytes"
}
dump_llvm() {
    local lib s0 s1 r; lib=$(readlink -f /usr/lib/libLLVM.so)
    [ -f "$lib" ] || { echo "no /usr/lib/libLLVM.so"; return 1; }
    rm -rf .work/ck-llvm; s0=$(date +%s.%N)
    rec desktop .work/ck-llvm --no-stat --dso "$lib" -- llvm-objdump -d /usr/lib/libz.so > /dev/null || return 1
    s1=$(date +%s.%N)
    gawk -v a="$s0" -v b="$s1" 'BEGIN { exit !(b - a < 10) }' || { echo "record with libLLVM took $(gawk -v a="$s0" -v b="$s1" 'BEGIN { print b - a }') s (limit 10)"; return 1; }
    r=$(same_dump .work/ck-llvm "$lib") || { echo "$r"; return 1; }
    gawk -v r="$r" 'BEGIN { split(r, a, " "); if (a[1] * 5 > a[2]) { print "ranged pick " a[1] " s is not under 1/5 of the full pass " a[2] " s"; exit 1 } print "libLLVM pick " a[1] " s, full " a[2] " s" }'
}
# G. the NDK is resolved before the mojo build
ndk() {
    local o s0 s1; s0=$(date +%s.%N)
    o=$(CW_NDK=/nonexistent ./corewait build flip 2>&1) && { echo "build flip passed without an NDK"; return 1; }
    s1=$(date +%s.%N)
    [[ $o == 'FAIL build: no NDK clang'* ]] || { echo "no FAIL build line: $(head -2 <<<"$o")"; return 1; }
    gawk -v a="$s0" -v b="$s1" 'BEGIN { exit !(b - a < 2) }' || { echo "took $(gawk -v a="$s0" -v b="$s1" 'BEGIN { print b - a }') s: the mojo build ran first"; return 1; }
    echo "$o"
}
# H. plug-in dispatch
plugin() {
    local z=libexec/corewait-zz o h u; mkdir -p libexec; printf '#!/bin/sh\n# corewait zz A   a test plug-in\necho plug "$@"\n' > $z; chmod +x $z
    o=$(./corewait zz a b 2>&1) || true; h=$(./corewait --help 2>&1 | grep -c 'corewait zz A' || true); rm -f $z; rmdir libexec 2> /dev/null || true
    [ "$o" = 'plug a b' ] || { echo "plug-in answered: $o"; return 1; }
    [ "$h" = 1 ] || { echo "--help lists the plug-in $h times"; return 1; }
    u=$(./corewait nosuch 2>&1) || true
    [[ $u == 'FAIL usage'* ]] || { echo "no FAIL usage for an unknown command: $u"; return 1; }
    echo "dispatch, --help line, FAIL usage"
}
# I. RAPL present but unreadable: say why there is no energy line
rapl() {
    local f=.work/rapl0 n; rm -f $f; : > $f; chmod 000 $f
    n=$(CW_RAPL=$f rec desktop .work/ck-rapl -- $probe chase 2>&1 | grep -c '^note: no energy line' || true)
    chmod 600 $f
    [ "$n" = 1 ] || { echo "$n 'note: no energy line' lines, want 1"; return 1; }
    echo "note printed once"
}

live mem16 mem16
live mem4 mem4
live keep-causes keep_causes
live elapsed elapsed
step merge-guard merge_guard
live merge-runs merge_runs
live auto-short auto_short
live auto-off auto_off
live auto-none auto_none
live auto-warn auto_warn
live dump-python dump_py
live dump-probe dump_probe
if [ -n "${CW_SLOW:-}" ]; then live dump-llvm dump_llvm; else echo "skip dump-llvm: CW_SLOW unset"; fi
step ndk ndk
step plugin plugin
live rapl rapl
if [ "$rc" = 0 ]; then echo "ok record driver"; else echo "FAIL record: see the lines above"; fi
exit "$rc"
