#!/usr/bin/env bash
# corewait lines: steps a to e on the frozen recording fixtures/lines/rec, step f on a fresh desktop record (skipped under CW_NO_RECORD=1)
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "FAIL lines $1: $2"; exit 1; }
if grep -q 'libexec/corewait-' corewait; then L=(./corewait lines); else L=(libexec/corewait-lines); fi
fx=fixtures/lines; mkdir -p .work
mem=$(grep -n 'HOT-MEM' $fx/kernel.c | cut -d: -f1); br=$(grep -n 'HOT-BRANCH' $fx/kernel.c | cut -d: -f1)
# the rows of one table of the output (line or inl): header word to blank line
tbl() { gawk -v t="$1" '$1 == t { f = 1; next } /^$/ { f = 0 } f' ; }

# a) golden columns, hottest line, branch line, inlined functions
out=$("${L[@]}" $fx/rec --top 5) || fail a "exit $? from ${L[*]} $fx/rec --top 5"
diff <(tbl line <<< "$out" | gawk '{ print $2, $9 }') $fx/golden-top.txt > .work/lines-a.diff || fail a "line table differs from $fx/golden-top.txt (.work/lines-a.diff)"
diff <(tbl inl <<< "$out" | gawk '{ print $2, $4 }') $fx/golden-inl.txt > .work/lines-a2.diff || fail a "inl table differs from $fx/golden-inl.txt (.work/lines-a2.diff)"
tbl line <<< "$out" | gawk -v w="./kernel.c:$mem" 'NR == 1 { exit !($9 == w && $3 == "mem") }' || fail a "hottest line is not ./kernel.c:$mem with cause mem"
all=$("${L[@]}" $fx/rec --top 100000000)
tbl line <<< "$all" | gawk -v w="./kernel.c:$br" '$9 == w { f = 1; exit !($3 == "branch") } END { if (!f) exit 1 }' || fail a "line ./kernel.c:$br has no branch cause"
for f in chase flip; do tbl inl <<< "$all" | gawk -v f="$f" '$NF == f { ok = 1 } END { exit !ok }' || fail a "inl table has no $f"; done
echo "ok lines a: golden top 5, hottest ./kernel.c:$mem mem, ./kernel.c:$br branch, inl names chase and flip"

# b) the line cycles add up to the total of show --causes
sum=$(tbl line <<< "$all" | gawk '{ s += $2 } END { printf "%.0f", s }')
tot=$(./corewait show $fx/rec --causes | gawk '$1 == "total" { print $2 }')
[ "$sum" = "$tot" ] || fail b "line cycles sum $sum, show --causes total $tot"
echo "ok lines b: line cycles sum $sum = total of show --causes"

# c) the listing: every source line once, cyc% on both marked lines
list=$("${L[@]}" $fx/rec --file $fx/kernel.c)
[ "$(wc -l <<< "$list")" = "$(wc -l < $fx/kernel.c)" ] || fail c "listing has $(wc -l <<< "$list") lines, kernel.c $(wc -l < $fx/kernel.c)"
for m in HOT-MEM HOT-BRANCH; do grep "$m" <<< "$list" | grep -Eq '^ +[0-9.]+% ' || fail c "no cyc% in the margin of the $m line"; done
echo "ok lines c: --file prints $(wc -l < $fx/kernel.c) source lines, cyc% on both marked lines"

# d) a record without lines.tsv whose binary changed: exit 1, nothing cached
d=.work/lines-d; rm -rf $d; mkdir -p $d; cp $fx/rec/{samples.tsv,stat.tsv,objdump.txt} $d/
gawk -F'\t' -v OFS='\t' '$1 == "sha256" { $2 = "0000000000000000000000000000000000000000000000000000000000000000" } $1 == "hostbin" { $2 = "'$fx'/kernel.c" } { print }' $fx/rec/meta.txt > $d/meta.txt
rc=0; m=$("${L[@]}" $d 2>&1) || rc=$?
[ "$rc" = 1 ] && grep -q "^FAIL lines: $fx/kernel.c changed since the record" <<< "$m" || fail d "exit $rc, output: $m"
[ ! -e $d/lines.tsv ] || fail d "lines.tsv left in $d"
echo "ok lines d: changed binary -> exit 1, $(head -1 <<< "$m")"

# e) a binary without line tables, and a fixture whose binary is gone: exit 1 and no lines.tsv left behind
if command -v clang > /dev/null; then
    clang -O2 $fx/kernel.c -o .work/kernel-nog
    gawk -F'\t' -v OFS='\t' -v s="$(sha256sum .work/kernel-nog | cut -d' ' -f1)" '$1 == "sha256" { $2 = s } $1 == "hostbin" { $2 = ".work/kernel-nog" } { print }' $fx/rec/meta.txt > $d/meta.txt
    rc=0; m=$("${L[@]}" $d 2>&1) || rc=$?
    [ "$rc" = 1 ] && grep -q '^FAIL lines: no line info in' <<< "$m" || fail e "no-g binary: exit $rc, output: $m"
    [ ! -e $d/lines.tsv ] || fail e "lines.tsv left in $d after the no-line-info failure"
fi
cp -r fixtures/desktop-chase .work/lines-e; rm -f .work/lines-e/lines.tsv
rc=0; m=$("${L[@]}" .work/lines-e 2>&1) || rc=$?
[ "$rc" = 1 ] && grep -q '^FAIL lines:' <<< "$m" || fail e "desktop-chase: exit $rc, output: $m"
[ ! -e .work/lines-e/lines.tsv ] || fail e "lines.tsv left in the copy of fixtures/desktop-chase"
echo "ok lines e: no line info and a missing binary -> exit 1, no lines.tsv"

# f) live: record a binary built with -g on the desktop
if [ -n "${CW_NO_RECORD:-}" ]; then echo "skip lines f: CW_NO_RECORD=1"; exit 0; fi
clang -O2 -g $fx/kernel.c -o .work/kernel; rm -rf .work/ck-lines
./corewait record desktop .work/ck-lines -- .work/kernel > /dev/null
top=$("${L[@]}" .work/ck-lines --top 3 | tbl line | gawk 'NR == 1 { print $9, $3 }')
case "$top" in *"kernel.c:$mem mem") ;; *) fail f "hottest line is '$top', want kernel.c:$mem mem" ;; esac
[ -s .work/ck-lines/lines.tsv ] || fail f ".work/ck-lines/lines.tsv missing"
echo "ok lines f: live record, hottest line $top"
