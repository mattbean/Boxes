#!/bin/zsh
# Regenerates Support/AppIcon.icns from scripts/make-icon.swift.
set -euo pipefail
cd "${0:A:h}/.."
work=$(mktemp -d)
trap 'rm -rf $work' EXIT
export SDKROOT=${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk}
swift scripts/make-icon.swift $work/icon-1024.png
mkdir $work/AppIcon.iconset
for pt in 16 32 128 256 512; do
  sips -z $pt $pt $work/icon-1024.png --out $work/AppIcon.iconset/icon_${pt}x${pt}.png >/dev/null
  sips -z $((pt * 2)) $((pt * 2)) $work/icon-1024.png --out $work/AppIcon.iconset/icon_${pt}x${pt}@2x.png >/dev/null
done
iconutil -c icns $work/AppIcon.iconset -o Support/AppIcon.icns
cp $work/icon-1024.png Support/AppIcon-1024.png
echo "✓ Support/AppIcon.icns"
