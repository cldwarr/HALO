#!/bin/bash
set -eo pipefail
Scripts/check.sh
build/v070/Build/Products/Debug/HALO.app/Contents/MacOS/HALO --smoke -language ru -rate 1 -widgets test -player off -files empty -fullscreen NO -pinned NO
