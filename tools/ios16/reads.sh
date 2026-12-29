#!/bin/bash
# Finds the reads of a model that iOS 16 does not follow, which Perception only counts: opens
# screens of a Debug build with tools/ios16/reads.c in it, and prints where each read was made.
# The app must be installed already (tools/ios16/smoke.sh does).
#
#   tools/ios16/reads.sh <Kettu.app> <simulator udid> <out folder> <screen>...
set -uo pipefail

app=$1 udid=$2 out=$3
shift 3
here=$(cd "$(dirname "$0")" && pwd)
fail=0
[ -f "$app/Kettu.debug.dylib" ] || { echo "error: no Kettu.debug.dylib in $app"; exit 1; }
xcrun simctl get_app_container "$udid" sh.kettu.ios app > /dev/null || exit 1
mkdir -p "$out"
out=$(cd "$out" && pwd)
xcrun -sdk iphonesimulator clang -arch x86_64 -mios-simulator-version-min=16.4 -dynamiclib \
  '-DREADS_IN="Kettu.debug.dylib"' -o "$out/reads.dylib" "$here/reads.c" || exit 1

for screen in "$@"; do
  name=${screen//[, ]/_}
  IFS=, read -ra arguments <<< "$screen"
  SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$out/reads.dylib" xcrun simctl launch --terminate-running-process \
    --stdout="$out/$name.reads" --stderr="$out/$name.reads" "$udid" sh.kettu.ios \
    -localNetworkNoteShown YES -KettuGallery "${arguments[@]}" > "$out/$name.reads-launch" 2>&1 || {
    echo "error: $screen did not open"
    cat "$out/$name.reads-launch"
    fail=1
    continue
  }
  pid=$(sed -n 's/^sh\.kettu\.ios: \([0-9][0-9]*\)$/\1/p' "$out/$name.reads-launch")
  sleep 25
  if [ -z "$pid" ] || ! kill -0 "$pid" 2> /dev/null; then
    echo "error: $screen did not stay up with reads.c"
    fail=1
  fi
  grep -q '^reads: loaded$' "$out/$name.reads" || { fail=1; echo "error: $screen opened without reads.c"; }
done
xcrun simctl terminate "$udid" sh.kettu.ios
shopt -s nullglob
"$here/reads.py" "$app/Kettu.debug.dylib" "$out"/*.reads | tee "$out/reads.txt" || fail=1
# The smoke run counted them in the log, so none here means the hook was never called.
if grep -q 'runtime-issues:PerceptionCore' "$out/faults.log" 2> /dev/null && \
  ! grep -Eq '^read( 0x[0-9a-f]+){2,}$' "$out"/*.reads /dev/null; then
  echo "error: the log has such reads, and none was caught"
  fail=1
fi
exit $fail
