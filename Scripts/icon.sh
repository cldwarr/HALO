#!/bin/bash
set -euo pipefail
out=HALO/Assets.xcassets/AppIcon.appiconset
mkdir -p "$out"
printf '{"info":{"author":"xcode","version":1}}\n' > HALO/Assets.xcassets/Contents.json
printf '{"images":[' > "$out/Contents.json"
separator=""
for points in 16 32 128 256 512; do
  for scale in 1 2; do
    name="icon-${points}@${scale}x.png"
    pixels=$((points*scale))
    sips -z "$pixels" "$pixels" Artwork/HALO.png --out "$out/$name" >/dev/null
    printf '%s{"idiom":"mac","size":"%sx%s","scale":"%sx","filename":"%s"}' "$separator" "$points" "$points" "$scale" "$name" >> "$out/Contents.json"
    separator=,
  done
done
printf '],"info":{"author":"xcode","version":1}}\n' >> "$out/Contents.json"
