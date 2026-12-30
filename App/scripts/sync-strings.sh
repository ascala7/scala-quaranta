#!/bin/zsh
# Adds every new player-facing string to Sources/Localizable.xcstrings and lists the ones still
# missing an Italian translation. Run after changing app text; then translate the listed strings
# (in Xcode's catalog editor, or by editing the JSON) and rebuild.
set -euo pipefail
cd "${0:A:h}/.."
dd=$(mktemp -d)
xcodebuild -project ScalaQuaranta.xcodeproj -scheme ScalaQuaranta -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$dd" build -quiet
files=("${(@f)$(find "$dd/Build/Intermediates.noindex" -name '*.stringsdata' -path '*ScalaQuaranta.build*' ! -path '*UITests*')}")
args=(); for f in $files; do args+=(--stringsdata "$f"); done
xcrun xcstringstool sync Sources/Localizable.xcstrings $args
python3 - <<'PY'
import json
s = json.load(open('Sources/Localizable.xcstrings'))['strings']
todo = [k for k, e in s.items() if e.get('shouldTranslate', True) and 'it' not in e.get('localizations', {})]
stale = [k for k, e in s.items() if e.get('extractionState') == 'stale']
print(f"{len(s)} strings; missing Italian: {len(todo)}")
for k in todo: print("  ", k)
if stale: print("No longer used (delete from the catalog):", *stale, sep="\n   ")
PY
