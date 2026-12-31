#!/bin/bash
# Runs integration_test/walk_test.dart on a new simulated iPhone and takes a
# picture at every "SHOT:name" in its log. On a Mac only.
#   tool/ios/walk.sh "iPhone 17" results/iphone-17
set -uo pipefail
model=$1
out=$2
mkdir -p "$out"
id=$(xcrun simctl create walk "$model") || exit 1
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b > /dev/null

flutter test integration_test/walk_test.dart -d "$id" 2>&1 |
  while IFS= read -r line; do
    printf '%s\n' "$line"
    case "$line" in
      *SHOT:*)
        name=$(printf '%s' "${line##*SHOT:}" | tr -cd 'a-z0-9-')
        xcrun simctl io "$id" screenshot "$out/$name.png" < /dev/null > /dev/null 2>&1
        ;;
    esac
  done | tee "$out/log.txt"
status=${PIPESTATUS[0]}

# Smaller, as they go into git.
for png in "$out"/*.png; do
  [ -e "$png" ] || continue
  sips -Z 1100 -s format jpeg "$png" --out "${png%.png}.jpg" > /dev/null && rm "$png"
done
xcrun simctl delete "$id"
exit "$status"
