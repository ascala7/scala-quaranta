#!/bin/zsh
# Renders the app icon from the SwiftUI view AppIconArt (the splash logo + name), so the icon
# always matches the splash screen. Re-run after changing the logo.
set -euo pipefail
here=${0:A:h}
icon="$here/../Sources/Assets.xcassets/AppIcon.appiconset"
tmp=$(mktemp -d)
swiftc -parse-as-library -O "$here/../Sources/Views/AppIconArt.swift" "$here/render-icon.swift" -o "$tmp/render-icon"
rm -rf "$icon"; mkdir -p "$icon"
"$tmp/render-icon" "$icon/icon.png"
rm -rf "$tmp"
cat > "$icon/Contents.json" <<JSON
{ "images" : [ { "filename" : "icon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" } ],
  "info" : { "author" : "xcode", "version" : 1 } }
JSON
