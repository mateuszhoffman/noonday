#!/usr/bin/env bash
# Release build to build/Noonday.app. --run also starts it.
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate --quiet
xcodebuild -project Noonday.xcodeproj -scheme Noonday -configuration Release -derivedDataPath build/dd -destination 'platform=macOS,arch=arm64' -quiet build
ditto build/dd/Build/Products/Release/Noonday.app build/Noonday.app
echo "built build/Noonday.app"
if [ "${1:-}" = "--run" ]; then open build/Noonday.app; fi
