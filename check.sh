#!/usr/bin/env bash
# Build Noonday and run its tests. Warnings are errors.
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate --quiet
result="$(mktemp -d)/test.xcresult"
xcodebuild -project Noonday.xcodeproj -scheme Noonday -derivedDataPath build/dd -destination 'platform=macOS,arch=arm64' -resultBundlePath "$result" -quiet test
xcrun xcresulttool get test-results summary --path "$result" --compact | /usr/bin/python3 -c '
import json, sys
s = json.load(sys.stdin)
print("check: %d tests passed, %d failed, %d skipped" % (s["passedTests"], s["failedTests"], s["skippedTests"]))
sys.exit(s["passedTests"] == 0 or s["failedTests"] > 0)'
# The keyboard and the menu bar click, in the real app on fixtures. Shows the popover for about three seconds.
build/dd/Build/Products/Debug/Noonday.app/Contents/MacOS/Noonday --demo busy --selftest
