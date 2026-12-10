#!/bin/zsh
# Builds Sources/Assets.xcassets/Cards from assets/cards: canonical 52 faces + back + joker,
# downscaled to 600px tall. Skips the duplicate "<name> 1.png"/"<name> 2.png" copies.
# Also builds the AppIcon from the card back. Re-run after changing source art.
set -euo pipefail
here=${0:A:h}
src="$here/../../assets/cards"
cat_dir="$here/../Sources/Assets.xcassets"
out="$cat_dir/Cards"
rm -rf "$out"
mkdir -p "$out"
print '{ "info" : { "author" : "xcode", "version" : 1 } }' > "$cat_dir/Contents.json"
print '{ "info" : { "author" : "xcode", "version" : 1 }, "properties" : { "provides-namespace" : false } }' > "$out/Contents.json"

add() { # add <source png> <asset name>
  local dir="$out/$2.imageset"
  mkdir -p "$dir"
  sips -Z 600 "$1" --out "$dir/$2.png" >/dev/null
  cat > "$dir/Contents.json" <<JSON
{ "images" : [ { "filename" : "$2.png", "idiom" : "universal" } ],
  "info" : { "author" : "xcode", "version" : 1 } }
JSON
}

for suit in Clubs Diamonds Hearts Spades; do
  for rank in A 2 3 4 5 6 7 8 9 10 Jack Queen King; do
    add "$src/${suit}_${rank}_black.png" "${suit}_${rank}"
  done
done
add "$src/card_back.png" card_back
add "$src/joker.png" joker

# App icon: card back, centred square crop.
icon="$cat_dir/AppIcon.appiconset"
rm -rf "$icon"; mkdir -p "$icon"
sips -c 1024 1024 "$src/card_back.png" --out "$icon/icon.png" >/dev/null
cat > "$icon/Contents.json" <<JSON
{ "images" : [ { "filename" : "icon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" } ],
  "info" : { "author" : "xcode", "version" : 1 } }
JSON
print "cards: $(ls "$out" | grep -c imageset) imagesets, $(du -sh "$out" | cut -f1)"
