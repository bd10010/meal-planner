#!/bin/bash
# Puts the newest Meal Planner on the family's iPhones. On the family Mac:
# double-click it in Finder. Needed at least every 7 days, as a free Apple
# account's apps stop opening after that. The data on the iPhones stays.
#
# First time only: Xcode installed and opened once, your Apple account added
# under Xcode > Settings > Accounts, and the iPhone plugged in.
#
# Never change the Apple account or the app's id (com.personal.mealplanner.family)
# and never delete the app from an iPhone: that loses its recipes (D-470).
set -uo pipefail
FLUTTER_VERSION=3.50.4
BRANCH=${MEAL_PLANNER_BRANCH:-main}

cd "$(dirname "$0")/../.." || exit 1
mkdir -p scratch
LOG="$PWD/scratch/install-log.txt"
exec > >(tee "$LOG") 2>&1

stop() {
  echo
  echo "STOPPED: $1"
  echo "Send this file: $LOG"
  exit 1
}

echo "== This Mac: macOS $(sw_vers -productVersion), $(uname -m)"
xcodebuild -version || stop "Xcode isn't ready. Install it from the App Store, then open it once."

echo "== Getting the newest version ($BRANCH)"
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  # Building changes a few project files. They're made again each time.
  git stash push -q -m "before install $(date +%F-%H%M)" || stop "Couldn't set local changes aside."
fi
git fetch -q origin "$BRANCH" || stop "Couldn't get the code. Is the Mac online, and signed in to GitHub?"
git checkout -q --detach FETCH_HEAD || stop "Couldn't switch to the newest code."
git log -1 --format='%h %s'

export PATH="$HOME/flutter-mealplanner/bin:$PATH"
if [ "$(git -C "$HOME/flutter-mealplanner" describe --tags 2> /dev/null)" != "$FLUTTER_VERSION" ]; then
  echo "== Getting Flutter $FLUTTER_VERSION (a few minutes, only this time)"
  [ ! -e "$HOME/flutter-mealplanner" ] || mv "$HOME/flutter-mealplanner" "$HOME/flutter-mealplanner-old-$(date +%s)"
  git clone -q --depth 1 -b "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$HOME/flutter-mealplanner" ||
    stop "Couldn't get Flutter."
fi
command -v pod > /dev/null || stop "CocoaPods is missing. Install it with: brew install cocoapods"

# The team is the Apple account's own. It's found in the Mac's certificates,
# and kept out of the code.
TEAM=$(security find-certificate -c "Apple Development" -p 2> /dev/null |
  openssl x509 -noout -subject 2> /dev/null | sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p')
[ -n "$TEAM" ] || stop "No Apple account in Xcode yet: Xcode > Settings > Accounts > + > Apple Account, then Manage Certificates > + > Apple Development."

echo "== Building (10 minutes the first time, then less)"
flutter pub get > /dev/null || stop "flutter pub get failed."
flutter build ios --config-only --release || stop "The project couldn't be prepared."
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/ios-family \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  DEVELOPMENT_TEAM="$TEAM" -quiet || stop "The build failed."
APP=build/ios-family/Build/Products/Release-iphoneos/Runner.app
[ -d "$APP" ] || stop "The build made no app."

echo "== Looking for iPhones (plugged in, or on the same Wi-Fi and unlocked)"
xcrun devicectl list devices --json-output scratch/devices.json > /dev/null || stop "Couldn't look for iPhones."
IPHONES=$(python3 - <<'PY'
import json
for d in json.load(open("scratch/devices.json"))["result"]["devices"]:
    if d["hardwareProperties"].get("deviceType") == "iPhone" and d["connectionProperties"].get("pairingState") == "paired":
        print(d["identifier"], d["deviceProperties"].get("name", "iPhone").replace(" ", "_"))
PY
)
[ -n "$IPHONES" ] || stop "No iPhone found. Plug it in, unlock it, tap Trust, and run this again."

failed=0
while read -r id name; do
  echo "-- $name"
  xcrun devicectl device install app --device "$id" "$APP" < /dev/null && echo "   done" || { echo "   NOT installed"; failed=1; }
done <<< "$IPHONES"

echo
[ "$failed" = 0 ] || stop "At least one iPhone didn't get it. Unlock it and run this again."
echo "ALL DONE. Run this again before $(date -v+7d '+%A %d %B')."
