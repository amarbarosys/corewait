#!/usr/bin/env bash
# Live gate for one device, or all six: record the probes and check each one's top cause, and that bw agrees with stream.
#   chase mem · stream mem (bw 1t within 30% of the stream probe's GB/s) · fmachain dep · branchy branch (busy when the
#   device has no mispredict event, said in the output) · busy busy. Writes .work/live-DEV.txt; timings are not gated.
# Usage: ./check-live.sh desktop|laptop|xiaomi|flip|oneplus|firestick|all [freeze]      freeze copies the recordings to fixtures/DEV-PROBE
#   all: one result line per device (LIVE OK | PENDING, not attached, nothing checked | FAIL step), .work/live-all.txt, exit 1 only on a FAIL
#   CW_LIVE_PROBES="chase stream" picks the probes (default: all five; the bw check runs only when stream is in the list)
#   CW_LIVE_PLAN=1 prints what would be rebuilt and run, and touches no device: an absent device gets a real check of its plan
set -euo pipefail
cd "$(dirname "$0")"
devs="desktop laptop xiaomi flip oneplus firestick"
dev=${1:?usage: ./check-live.sh desktop|laptop|xiaomi|flip|oneplus|firestick|all [freeze]}
fail() { echo "FAIL $1: $2"; exit 1; }
declare -A want=([chase]=mem [stream]=mem [fmachain]=dep [branchy]=branch [busy]=busy)
probes=${CW_LIVE_PROBES:-chase stream fmachain branchy busy}
for p in $probes; do [ -n "${want[$p]:-}" ] || fail probes "unknown probe '$p' in CW_LIVE_PROBES (chase stream fmachain branchy busy)"; done
case " $devs all " in *" $dev "*) ;; *) fail device "unknown device '$dev' (${devs// /|}|all)" ;; esac

# the sources a device's probe is built from: the stick builds the C twin, every other device the Mojo probe and its shim
srcs() { if [ "$dev" = firestick ]; then echo probes/cwprobe32.c; else echo probes/cwprobe.mojo probes/kgen_shim.c; fi; }
# the sources newer than build/cwprobe-DEV, or "missing"
stale() {
    local s r=""; [ -e build/cwprobe-"$dev" ] || { echo missing; return; }
    for s in $(srcs); do [ build/cwprobe-"$dev" -nt "$s" ] || r="$r $s"; done
    echo "${r# }"
}

plan() {
    local s p; s=$(stale)
    case "$s" in "") echo "fresh build/cwprobe-$dev" ;; missing) echo "rebuild build/cwprobe-$dev (missing)" ;; *) echo "rebuild build/cwprobe-$dev ($s newer)" ;; esac
    for p in $probes; do echo "run ./corewait record $dev .work/live-$dev/$p -- build/cwprobe-$dev $p, top cause of ${p}_k must be ${want[$p]}"; done
    case " $probes " in *" stream "*) echo "run ./corewait bw $dev, 1t within 30% of the stream probe" ;; esac
    [ "${2:-}" != freeze ] || echo "freeze: scrubbed copies to fixtures/$dev-<probe> for ${probes}"
    echo "PLAN $dev"
}

live() {
    local p out got ach bw1
    [ -z "$(stale)" ] || ./corewait build "$dev"
    for p in $probes; do
        out=.work/live-$dev/$p; rm -rf "$out"
        ./corewait record "$dev" "$out" -- build/cwprobe-"$dev" "$p"
        ./corewait show "$out" --fn "${p}_k" --causes | tee "$out/causes.txt"
        got=$(gawk '$1 ~ /^(mem|fe|dep|branch|busy)$/ && $2 + 0 > best { best = $2 + 0; got = $1 } END { print got }' "$out/causes.txt")
        if [ "$p" = branchy ] && ! grep -q '^br	' "$out/samples.tsv" && [ "$got" = busy ]; then
            echo "note: $dev has no mispredict event, busy accepted for branchy"; got=branch
        fi
        [ "$got" = "${want[$p]}" ] || fail "$p" "top cause of ${p}_k is $got, want ${want[$p]} ($out/causes.txt)"
        echo "ok $dev $p: ${p}_k top cause $got"
        if [ "${2:-}" = freeze ]; then
            rm -rf "fixtures/$dev-$p"; mkdir -p "fixtures/$dev-$p"; cp "$out"/{samples.tsv,stat.tsv,objdump.txt,run.txt} "fixtures/$dev-$p/"
            # meta.txt without the host path: hostbin and command relative to the repo
            gawk -F'\t' -v OFS='\t' -v d="$PWD/" 'function rel(s, i) { while ((i = index(s, d))) s = substr(s, 1, i - 1) substr(s, i + length(d)); return s }
                $1 == "hostbin" || $1 == "command" { $2 = rel($2) } { print }' "$out/meta.txt" > "fixtures/$dev-$p/meta.txt"
        fi
    done
    case " $probes " in *" stream "*)
        ach=$(gawk '/GBps/ { print $NF }' .work/live-"$dev"/stream/run.txt | tail -1)
        bw1=$(./corewait bw "$dev" | tee /dev/stderr | gawk '{ for (i = 1; i <= NF; i++) if ($i ~ /^1t=/) { sub(/1t=/, "", $i); print $i } }')
        gawk -v a="$ach" -v b="$bw1" 'BEGIN { exit !(a > 0 && b > 0 && b / a >= 0.7 && b / a <= 1.3) }' || fail bw "bw 1t $bw1 GB/s vs stream probe $ach GB/s differ by more than 30%"
        echo "ok $dev bw: 1t $bw1 GB/s within 30% of the stream probe's $ach GB/s" ;;
    esac
    echo "LIVE OK $dev"
}

mkdir -p .work
if [ "$dev" = all ]; then
    if [ -n "${CW_LIVE_PLAN:-}" ]; then rc=0; for d in $devs; do "$0" "$d" "${2:-}" || rc=1; done; exit $rc; fi
    res=""; rc=0
    for d in $devs; do
        o=$("$0" "$d" "${2:-}" 2>&1) || rc=1
        r=$(printf '%s\n' "$o" | tail -1)
        case "$r" in FAIL*) r="$r [$d]" ;; esac
        res="$res$r"$'\n'
    done
    printf '%s' "$res" | tee .work/live-all.txt
    exit $rc
fi
[ -z "${CW_LIVE_PLAN:-}" ] || { plan "$@"; exit 0; }
rc=0; ./corewait attached "$dev" || rc=$?
[ "$rc" = 3 ] && { echo "PENDING $dev: not attached, nothing checked"; exit 0; }
[ "$rc" = 0 ] || { echo "FAIL attached: $dev is not configured (exit $rc)"; exit 1; }
live "$@" 2>&1 | tee ".work/live-$dev.txt"
exit "${PIPESTATUS[0]}"
