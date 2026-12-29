#!/bin/bash
# Opens a Debug build on an iOS 16 simulator, on made-up data, and keeps a picture and the log of
# each screen. Fails when the app does not stay up.
#
#   tools/ios16/smoke.sh <Kettu.app> <simulator udid> <out folder> <screen>...
#
# A screen is what follows -KettuGallery, with any other launch arguments after commas.
set -uo pipefail

app=$1 udid=$2 out=$3
shift 3
id=sh.kettu.ios
fail=0
mkdir -p "$out"
xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl install "$udid" "$app" || exit 1

for screen in "$@"; do
  name=${screen//[, ]/_}
  IFS=, read -ra arguments <<< "$screen"
  xcrun simctl terminate "$udid" $id 2> /dev/null
  xcrun simctl launch --stdout="$out/$name.txt" --stderr="$out/$name.txt" "$udid" $id \
    -localNetworkNoteShown YES -KettuGallery "${arguments[@]}" > "$out/$name.pid" 2>&1
  pid=$(sed -n 's/.*: //p' "$out/$name.pid")
  rm "$out/$name.pid"
  sleep 8
  xcrun simctl io "$udid" screenshot "$out/$name.png" > /dev/null 2>&1
  if [ -n "$pid" ] && kill -0 "$pid" 2> /dev/null; then
    echo "ok $screen"
  else
    echo "error: $screen did not stay up"
    fail=1
  fi
done
xcrun simctl spawn "$udid" log show --last 15m --style compact --predicate \
  'process == "Kettu" AND (messageType == fault OR messageType == error)' > "$out/faults.log" 2>&1
cp ~/Library/Logs/DiagnosticReports/Kettu* "$out" 2> /dev/null
echo "$(grep -c 'Perceptible state was accessed' "$out/faults.log") reads of a model that iOS 16 does not follow"
exit $fail
