#!/bin/bash
# Packs an unsigned Kettu.app as an IPA for TrollStore: each binary gets an ad-hoc signature that
# carries its entitlements, which TrollStore keeps when it signs the app again on the phone.
#
#   tools/ios16/pack.sh <Kettu.app> <out.ipa>
set -euo pipefail

app=$1
out=$2
repo=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Stands where Apple's team prefix would; no team has it. The Keychain files what the app keeps
# under it, so a new one would lose the pairings.
prefix=KETTU00016

plist() { /usr/libexec/PlistBuddy -c "$2" "$1"; }

sign() { # <bundle> <entitlements in the repository>
  local id file="$work/$(basename "$1").plist"
  id=$(plist "$1/Info.plist" 'Print :CFBundleIdentifier')
  sed "s/\$(AppIdentifierPrefix)/$prefix./g" "$repo/$2" > "$file"
  # Apple grants these two only to its own account's profile for the app.
  plist "$file" 'Delete :aps-environment' 2>/dev/null || true
  plist "$file" 'Delete :com.apple.developer.associated-domains' 2>/dev/null || true
  plist "$file" "Add :application-identifier string $prefix.$id"
  plutil -lint -s "$file"
  codesign --force --sign - --generate-entitlement-der --entitlements "$file" "$1"
}

mkdir "$work/Payload"
cp -R "$app" "$work/Payload/Kettu.app"
app="$work/Payload/Kettu.app"

find "$app" \( -name '*.dylib' -o -name '*.framework' \) -prune -print0 |
  while IFS= read -r -d '' library; do codesign --force --sign - "$library"; done
sign "$app/PlugIns/KettuShare.appex" KettuShare/KettuShare.entitlements
sign "$app/PlugIns/KettuNotifications.appex" KettuNotifications/KettuNotifications.entitlements
sign "$app" Kettu/Kettu.entitlements

# What would keep it from starting on iOS 16.6.
fail=0
complain() { echo "error: $1"; fail=1; }
[ ! -e "$app/PlugIns/KettuWidgets.appex" ] || complain "the widgets are in the app"
for bundle in "$app" "$app"/PlugIns/*.appex; do
  name=$(basename "$bundle")
  binary="$bundle/$(plist "$bundle/Info.plist" 'Print :CFBundleExecutable')"
  least=$(plist "$bundle/Info.plist" 'Print :MinimumOSVersion')
  echo "== $name: iOS $least, $(lipo -archs "$binary"), $(du -h "$binary" | cut -f1)"
  [ "$least" = 16.4 ] || complain "$name asks for iOS $least"
  codesign --verify --strict "$bundle" || complain "$name has a broken signature"
  codesign -d --entitlements - --xml "$bundle" 2>/dev/null | plutil -p - || complain "$name has no entitlements"
  # Libraries that came after iOS 16 may only be linked weakly.
  late=$(otool -L "$binary" | grep -E 'Observation|Synchronization|SwiftUICore|SwiftData|TipKit|/Translation|WebKit_SwiftUI' | grep -v 'weak' || true)
  [ -z "$late" ] || complain "$name needs a library iOS 16 does not have:$late"
done
[ $fail = 0 ]

mkdir -p "$(dirname "$out")"
out=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")
rm -f "$out"
(cd "$work" && zip -qry "$out" Payload)
ls -lh "$out"
