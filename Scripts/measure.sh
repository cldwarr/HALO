#!/bin/bash
set -eu
build/v070/Build/Products/Release/HALO.app/Contents/MacOS/HALO --measure -widgets test -player off -files empty &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
sleep 8
for i in {1..10}; do
  ps -p "$pid" -o pid,etime,%cpu,rss,time
  sleep 2
done
vmmap -summary "$pid" | grep 'Physical footprint'
