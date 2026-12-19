#!/bin/zsh
# Builds Sources/Assets.xcassets/Cards from the SVG deck in assets/cards (52 faces named like
# "AS", "TD", "KH"; backs "1B"/"2B"; jokers "1J"/"2J"). Cards stay vector in the catalog
# (preserves-vector-representation), so they are sharp at any size. Re-run after changing
# source art; set BACK/JOKER to use the other designs. (The app icon: make-app-icon.sh.)
set -euo pipefail
here=${0:A:h}
src="$here/../../assets/cards"
cat_dir="$here/../Sources/Assets.xcassets"
out="$cat_dir/Cards"
BACK=2B    # red back (1B = black)
JOKER=1J   # colour joker (2J = outline)

# Check the whole deck is there before touching the catalog.
for f in {A,2,3,4,5,6,7,8,9,T,J,Q,K}{C,D,H,S} $BACK $JOKER; do
  [[ -f "$src/$f.svg" ]] || { print -u2 "missing $src/$f.svg"; exit 1; }
done

rm -rf "$out"
mkdir -p "$out"
print '{ "info" : { "author" : "xcode", "version" : 1 } }' > "$cat_dir/Contents.json"
print '{ "info" : { "author" : "xcode", "version" : 1 }, "properties" : { "provides-namespace" : false } }' > "$out/Contents.json"

add() { # add <source svg> <asset name>
  local dir="$out/$2.imageset"
  mkdir -p "$dir"
  # Flattened: Apple's SVG renderer misplaces <symbol>/<use> instances (see flatten-svg.py).
  python3 -I "$here/flatten-svg.py" "$1" "$dir/$2.svg"
  cat > "$dir/Contents.json" <<JSON
{ "images" : [ { "filename" : "$2.svg", "idiom" : "universal" } ],
  "info" : { "author" : "xcode", "version" : 1 },
  "properties" : { "preserves-vector-representation" : true } }
JSON
}

typeset -A suits ranks
suits=(C Clubs D Diamonds H Hearts S Spades)
ranks=(A A 2 2 3 3 4 4 5 5 6 6 7 7 8 8 9 9 T 10 J Jack Q Queen K King)
for s in C D H S; do
  for r in A 2 3 4 5 6 7 8 9 T J Q K; do
    add "$src/$r$s.svg" "${suits[$s]}_${ranks[$r]}"
  done
done
add "$src/$BACK.svg" card_back
add "$src/$JOKER.svg" joker

print "cards: $(ls "$out" | grep -c imageset) imagesets, $(du -sh "$out" | cut -f1)"
