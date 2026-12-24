#!/bin/zsh
# Renders the App Store product page header (3840 × 1646, 21:9) from the splash logo and the
# game's card art: assets/appstore/header.png. Upload it in App Store Connect under the version's
# Header and Search Results (or the Asset Library). Re-run after changing the logo or card art.
set -euo pipefail
here=${0:A:h}
out=${1:-$here/../../assets/appstore/header.png}
tmp=$(mktemp -d)
swiftc -parse-as-library -O "$here/../Sources/Views/AppIconArt.swift" "$here/render-header.swift" -o "$tmp/render-header"
"$tmp/render-header" "${out:A}" "$here/../Sources/Assets.xcassets/Cards"
rm -rf "$tmp"
