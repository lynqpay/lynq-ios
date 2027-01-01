#!/bin/sh
# Runs the unit tests on an installed iPhone simulator and builds the demo app.
set -eu
cd "$(dirname "$0")/.."

device=$(xcrun simctl list devices available | sed -n 's/^ *iPhone.*(\([0-9A-F-]\{36\}\)).*/\1/p' | head -1)
[ -n "$device" ] || { echo "error: no iPhone simulator is installed" >&2; exit 1; }

xcodebuild test -quiet -scheme Lynq -destination "id=$device"
xcodebuild build -quiet -project Example/LynqDemo.xcodeproj -scheme LynqDemo \
  -destination 'generic/platform=iOS Simulator'
echo "Tests passed and the demo builds."
