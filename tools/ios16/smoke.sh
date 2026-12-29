#!/bin/bash
# Opens a Debug build on an iOS 16 simulator, on made-up data, and keeps a picture and the log of
# each screen, then of pages that links open in the running app. Fails when the app does not stay up.
#
#   tools/ios16/smoke.sh <Kettu.app> <simulator udid> <out folder> <screen>...
#
# A screen is what follows -KettuGallery, with any other launch arguments after commas.
set -uo pipefail

app=$1 udid=$2 out=$3
shift 3
id=sh.kettu.ios
here=$(cd "$(dirname "$0")" && pwd)
fail=0
mkdir -p "$out"
# The simulator opens the files the app writes to, and it runs in another folder.
out=$(cd "$out" && pwd)
xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl install "$udid" "$app" || exit 1
# Links open without the system asking first whether they may.
links=0
approval=(com.apple.launchservices.schemeapproval "com.apple.CoreSimulator.CoreSimulatorBridge-->kettu")
xcrun simctl spawn "$udid" defaults write "${approval[@]}" -string "$id"
if [ "$(xcrun simctl spawn "$udid" defaults read "${approval[@]}")" != "$id" ]; then
  echo "error: the app's links are not approved"
  fail=1
  links=1
fi
if ! xcrun -sdk iphonesimulator swiftc -target x86_64-apple-ios16.4-simulator -o "$out/bindings" "$here/bindings.swift"; then
  echo "error: bindings.swift did not build"
  fail=1
elif ! xcrun simctl spawn "$udid" "$out/bindings"; then
  echo "error: bindings.swift did not run, or a binding is not read as it is made"
  fail=1
fi

# After the first failure: what the system said of it, and whether the app starts when
# its output goes nowhere.
explain() {
  xcrun simctl spawn "$udid" log show --last 1m --style compact --predicate \
    "eventMessage CONTAINS[c] '$id' OR process IN {'Kettu', 'SpringBoard', 'runningboardd', 'launchd_sim', 'amfid'}" \
    > "$out/launch.log" 2>&1
  xcrun simctl terminate "$udid" $id 2> /dev/null
  echo "the same without files for its output:"
  xcrun simctl launch "$udid" $id -localNetworkNoteShown YES -KettuGallery "${arguments[@]}" 2>&1
  echo "simctl launch: $?"
  sleep 15
  xcrun simctl io "$udid" screenshot "$out/plain.png" > /dev/null 2>&1
}

# A simulator just made is slow, and its first screens would still be blank in their pictures.
xcrun simctl launch "$udid" $id -localNetworkNoteShown YES -KettuGallery demo > /dev/null 2>&1
sleep 75

explained=0
for screen in "$@"; do
  name=${screen//[, ]/_}
  IFS=, read -ra arguments <<< "$screen"
  xcrun simctl terminate "$udid" $id 2> /dev/null
  xcrun simctl launch --stdout="$out/$name.txt" --stderr="$out/$name.txt" "$udid" $id \
    -localNetworkNoteShown YES -KettuGallery "${arguments[@]}" > "$out/$name.launch" 2>&1
  echo "simctl launch: $?" >> "$out/$name.launch"
  pid=$(sed -n "s/^$id: \([0-9][0-9]*\)$/\1/p" "$out/$name.launch")
  sleep 15
  xcrun simctl io "$udid" screenshot "$out/$name.png" > /dev/null 2>&1
  if [ -n "$pid" ] && kill -0 "$pid" 2> /dev/null; then
    echo "ok $screen"
  else
    echo "error: $screen did not stay up"
    cat "$out/$name.launch"
    tail -n 20 "$out/$name.txt" 2> /dev/null
    [ $explained = 1 ] || explain
    explained=1
    fail=1
  fi
done

# A page over the home page, another tab and a sheet: each shows only if a view follows the change.
xcrun simctl launch --terminate-running-process "$udid" $id -localNetworkNoteShown YES -KettuGallery home \
  > "$out/links.launch" 2>&1
pid=$(sed -n "s/^$id: \([0-9][0-9]*\)$/\1/p" "$out/links.launch")
sleep 15
for link in usage inbox pairing; do
  xcrun simctl openurl "$udid" "kettu://$link" || { fail=1; links=1; }
  sleep 8
  xcrun simctl io "$udid" screenshot "$out/link-$link.png" > /dev/null 2>&1 || {
    echo "error: no picture of $link"
    fail=1
    links=1
  }
done
if [ -n "$pid" ] && kill -0 "$pid" 2> /dev/null; then
  [ $links = 1 ] || echo "ok links"
else
  echo "error: the app did not stay up over links"
  cat "$out/links.launch"
  fail=1
fi

xcrun simctl spawn "$udid" log show --last 45m --style compact --predicate \
  'process == "Kettu" AND (messageType == fault OR messageType == error)' > "$out/faults.log" 2>&1
cp ~/Library/Logs/DiagnosticReports/Kettu* "$out" 2> /dev/null
# The log cannot show the words of Perception's warnings. tools/ios16/reads.sh finds their places.
echo "$(grep -c 'runtime-issues:PerceptionCore' "$out/faults.log") reads of a model that iOS 16 does not follow"
exit $fail
