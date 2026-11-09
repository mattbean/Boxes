#!/bin/zsh
# Builds Boxes.app with swiftc directly (no Xcode needed).
#   scripts/build.sh            release build → build/Boxes.app
#   scripts/build.sh debug      debug build with the self-test → build/debug/Boxes.app
#   scripts/build.sh test       runs the checks in Sources/BoxesChecks
set -euo pipefail
cd "${0:A:h}/.."

mode=${1:-release}
# Use the newest macOS SDK this compiler can actually read (Command Line Tools
# sometimes ship an SDK that's ahead of their compiler).
if [[ -z ${SDKROOT:-} ]]; then
  default_sdk=$(xcrun --sdk macosx --show-sdk-path)
  for sdk in $default_sdk ${(On)$(print -l ${default_sdk:h}/MacOSX[0-9]*.sdk(N))}; do
    if echo 'import SwiftUI' | swiftc -typecheck -sdk $sdk -target arm64-apple-macos26.0 - 2>/dev/null; then
      export SDKROOT=$sdk
      break
    fi
  done
fi
echo "SDK: ${SDKROOT:t}"
common=(-target arm64-apple-macos26.0 -swift-version 6 -default-isolation MainActor)

out=.build/$mode
mkdir -p $out
case $mode in
  release) flags=(-O) ;;
  *)       flags=(-Onone -g -DDEBUG -enable-testing) ;;
esac

echo "→ BoxesKit"
swiftc $common $flags -parse-as-library -module-name BoxesKit \
  -emit-module -emit-module-path $out/BoxesKit.swiftmodule \
  -emit-library -static -o $out/libBoxesKit.a Sources/BoxesKit/*.swift

if [[ $mode == test ]]; then
  echo "→ checks"
  swiftc $common $flags -parse-as-library -module-name BoxesChecks -I $out -L $out -lBoxesKit \
    -o $out/BoxesChecks Sources/BoxesChecks/*.swift
  exec $out/BoxesChecks
fi

echo "→ Boxes"
swiftc $common $flags -parse-as-library -module-name Boxes -I $out -L $out -lBoxesKit \
  -o $out/Boxes Sources/Boxes/*.swift

app=build/Boxes.app
[[ $mode == release ]] || app=build/$mode/Boxes.app
rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp $out/Boxes $app/Contents/MacOS/Boxes
cp Support/Info.plist $app/Contents/Info.plist
[[ -f Support/AppIcon.icns ]] && cp Support/AppIcon.icns $app/Contents/Resources/
codesign --force --sign - $app >/dev/null
echo "✓ $app"
