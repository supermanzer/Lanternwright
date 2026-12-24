#!/bin/sh
# The whole selftest, split into N processes side by side: sh scripts/selftest-shards.sh [N, 7] [log dir]. Every check runs once. Prints the failures, the counts and each shard's exit code.
n="${1:-7}"; out="${2:-.scratch/shards}"; mkdir -p "$out"
i=0; logs=""
while [ "$i" -lt "$n" ]; do
  ( SELFTEST_SHARD="$i/$n" .build/release/Lanternwright --selftest > "$out/$i.log" 2> "$out/$i.time"; echo "exit $?" >> "$out/$i.log" ) &
  logs="$logs $out/$i.log"; i=$((i + 1))
done
wait
cat $logs | grep -E "^FAIL|^exit"
echo "PASS $(cat $logs | grep -c '^PASS')  FAIL $(cat $logs | grep -c '^FAIL')"
