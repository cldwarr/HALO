#!/bin/bash
set -eo pipefail
xcodebuild -project HALO.xcodeproj -scheme HALO -configuration "${1:-Debug}" -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/v060 -quiet build
swift test
