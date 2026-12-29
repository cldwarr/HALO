#!/bin/bash
set -eo pipefail
Scripts/check.sh Release
product=build/v070/Build/Products/Release/HALO.app
codesign --verify --strict --verbose=2 "$product"
mkdir -p build/Distribution-0.7.0
ditto "$product" build/Distribution-0.7.0/HALO.app
if [[ ! -e build/Distribution-0.7.0/Applications ]]; then ln -s /Applications build/Distribution-0.7.0/Applications; fi
hdiutil create -ov -format UDZO -volname HALO -srcfolder build/Distribution-0.7.0 build/HALO-0.7.0.dmg
hdiutil verify build/HALO-0.7.0.dmg
