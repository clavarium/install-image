#!/bin/sh
# Cut the install image into pieces under 100 MB and write manifest.json.
# Usage: sh pieces.sh IMAGE OUTDIR
set -e
img="$1"; out="$2"
mkdir -p "$out"
size=$(stat -c %s "$img")
sum=$(sha256sum "$img" | cut -d' ' -f1)
off=$(grep -abo '"\$schema": "https://clavarium.org/install/settings-v1.json"' "$img" | head -1 | cut -d: -f1)
off=$((off - 4))
split -b 90M -d -a 2 "$img" "$out/clavarium-install.img.part"
parts=""
for p in "$out"/clavarium-install.img.part*; do
  n=$(basename "$p"); s=$(stat -c %s "$p")
  parts="$parts${parts:+,}{\"name\":\"$n\",\"size\":$s}"
done
printf '{"version":1,"size":%s,"sha256":"%s","settings_offset":%s,"parts":[%s]}\n' "$size" "$sum" "$off" "$parts" > "$out/manifest.json"
cat "$out/manifest.json"
