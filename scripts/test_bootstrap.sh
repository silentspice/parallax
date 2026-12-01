#!/bin/bash
#
# Tests for bootstrap.sh. Builds a fake clone in a temp dir; needs no Xcode.
# Usage: scripts/test_bootstrap.sh

HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0

check() {  # check <name> <condition-result 0|1>
  if [ "$2" = 0 ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "FAIL $1"; fi
}

# newclone <name>: <T>/<name>/<folder>/scripts holds bootstrap.sh and the template, with the engine
# beside it (SSS-401; NetrekProtocol comes by URL). bareclone leaves it out.
bareclone() {
  mkdir -p "$T/$1/${2:-parallax}/scripts"
  cp "$HERE/bootstrap.sh" "$T/$1/${2:-parallax}/scripts/"
  cp -R "$HERE/stub-ParallaxMissions" "$T/$1/${2:-parallax}/scripts/"
  echo "$T/$1/${2:-parallax}"
}
newclone() {
  local c
  c=$(bareclone "$@")
  mkdir -p "$c/../NetrekServerLib" && echo "// swift-tools-version:5.9" > "$c/../NetrekServerLib/Package.swift"
  echo "$c"
}

# 1. Nothing beside the clone: writes the stub, one line, exit 0.
c=$(newclone fresh)
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
check "fresh: exit 0" $rc
check "fresh: one line" $([ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && echo 0 || echo 1)
check "fresh: says stub written" $([[ "$out" == *"Wrote the open-source stub"* ]] && echo 0 || echo 1)
check "fresh: marker present" $([ -e "$c/../ParallaxMissions/.parallax-missions-stub" ] && echo 0 || echo 1)
check "fresh: Package.swift present" $([ -f "$c/../ParallaxMissions/Package.swift" ] && echo 0 || echo 1)
check "fresh: source present" $([ -f "$c/../ParallaxMissions/Sources/ParallaxMissions/ParallaxMissions.swift" ] && echo 0 || echo 1)
check "fresh: folder name filled in" $(grep -q '"../parallax/Packages/SinglePlayerAPI"' "$c/../ParallaxMissions/Package.swift" && echo 0 || echo 1)

# 1b. The stub has no studio identity, so the build keeps the placeholders in Config/Shared.xcconfig
# (SSS-392); nothing private moved in. It has an empty Studio.xcconfig of its own, so a stub nested
# below a real ParallaxMissions never reads that one (SSS-400).
check "fresh: Studio.xcconfig exists" $([ -f "$c/../ParallaxMissions/Config/Studio.xcconfig" ] && echo 0 || echo 1)
# every line is blank or a // comment: no setting of any spelling (digits, NAME[sdk=...], #include) gets in
check "fresh: Studio.xcconfig has only comments" $([ -z "$(grep -vE '^[[:space:]]*(//.*)?$' "$c/../ParallaxMissions/Config/Studio.xcconfig")" ] && echo 0 || echo 1)
check "fresh: no storekit file" $([ -z "$(find "$c/../ParallaxMissions" -name '*.storekit' -o -name '*.entitlements' | head -1)" ] && echo 0 || echo 1)
check "fresh: placeholder icon in" $([ -f "$c/../ParallaxMissions/Assets/AppIcon.icon/icon.json" ] && [ -d "$c/../ParallaxMissions/Assets/TV/StudioArt.xcassets/Placeholder Icon.brandassets" ] && echo 0 || echo 1)
check "fresh: all three catalogs" $([ -f "$c/../ParallaxMissions/Assets/iPad/StudioArt.xcassets/Contents.json" ] && [ -f "$c/../ParallaxMissions/Assets/Mac/StudioArt.xcassets/Contents.json" ] && [ -f "$c/../ParallaxMissions/Assets/TV/StudioArt.xcassets/Contents.json" ] && echo 0 || echo 1)
check "fresh: no studio art in the stub" $([ -z "$(find "$c/../ParallaxMissions/Assets" -name 'Badge-*' -o -name '*.svg' -path '*square-*' | head -1)" ] && echo 0 || echo 1)
check "fresh: no scripts" $([ ! -e "$c/../ParallaxMissions/scripts" ] && echo 0 || echo 1)

# 2. Run again: it is the stub, nothing changes.
before=$(cd "$c/../ParallaxMissions" && find . -type f -print0 | sort -z | xargs -0 shasum | shasum)
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
after=$(cd "$c/../ParallaxMissions" && find . -type f -print0 | sort -z | xargs -0 shasum | shasum)
check "again: exit 0" $rc
check "again: says it is the stub" $([[ "$out" == *"already the open-source stub"* ]] && echo 0 || echo 1)
check "again: one line" $([ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && echo 0 || echo 1)
check "again: nothing changed" $([ "$before" = "$after" ] && echo 0 || echo 1)

# 3. A real checkout: reported, never touched.
c=$(newclone real)
mkdir -p "$c/../ParallaxMissions/Sources/ParallaxMissions"
echo "// real" > "$c/../ParallaxMissions/Sources/ParallaxMissions/Real.swift"
touch "$c/../ParallaxMissions/Package.swift"
before=$(cd "$c/../ParallaxMissions" && find . -type f -print0 | sort -z | xargs -0 shasum | shasum)
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
after=$(cd "$c/../ParallaxMissions" && find . -type f -print0 | sort -z | xargs -0 shasum | shasum)
check "real: exit 0" $rc
check "real: says real checkout" $([[ "$out" == *"real checkout"* ]] && echo 0 || echo 1)
check "real: one line" $([ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && echo 0 || echo 1)
check "real: nothing changed" $([ "$before" = "$after" ] && echo 0 || echo 1)
check "real: no marker added" $([ ! -e "$c/../ParallaxMissions/.parallax-missions-stub" ] && echo 0 || echo 1)

# 4. Something else is there: refuses, changes nothing.
c=$(newclone odd)
mkdir -p "$c/../ParallaxMissions"; echo keep > "$c/../ParallaxMissions/notes.txt"
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
check "odd: exit non-zero" $([ $rc != 0 ] && echo 0 || echo 1)
check "odd: one line" $([ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && echo 0 || echo 1)
check "odd: left alone" $([ "$(ls -A "$c/../ParallaxMissions")" = "notes.txt" ] && echo 0 || echo 1)

# 5. A clone folder with another name gets its own name in the stub.
c=$(newclone renamed Parallax)
"$c/scripts/bootstrap.sh" >/dev/null 2>&1
check "renamed: folder name used" $(grep -q '"../Parallax/Packages/SinglePlayerAPI"' "$c/../ParallaxMissions/Package.swift" && echo 0 || echo 1)

# 6. A stub made before the placeholder art (no Assets/): the missing template files are added,
# nothing that exists is overwritten, and a second run changes nothing.
c=$(newclone old)
mkdir -p "$c/../ParallaxMissions"
cp -R "$c/scripts/stub-ParallaxMissions/." "$c/../ParallaxMissions/"
sed -i.bak "s|PARALLAX_DIR|$(basename "$c")|" "$c/../ParallaxMissions/Package.swift" && rm "$c/../ParallaxMissions/Package.swift.bak"
rm -rf "$c/../ParallaxMissions/Assets" "$c/../ParallaxMissions/Config" "$c/../ParallaxMissions/Sources/ParallaxMissions/BrandPalette.swift"
echo "my own notes" >> "$c/../ParallaxMissions/README.md"
echo "// edited" >> "$c/../ParallaxMissions/Sources/ParallaxMissions/ParallaxMissions.swift"
sums_before=$(shasum "$c/../ParallaxMissions/README.md" "$c/../ParallaxMissions/Package.swift" "$c/../ParallaxMissions/Sources/ParallaxMissions/ParallaxMissions.swift" | shasum)
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
check "old stub: exit 0" $rc
check "old stub: one line" $([ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && echo 0 || echo 1)
check "old stub: says what it added" $([[ "$out" == *"Added"*"missing"* ]] && echo 0 || echo 1)
check "old stub: gets its empty Studio.xcconfig" $([ -f "$c/../ParallaxMissions/Config/Studio.xcconfig" ] && echo 0 || echo 1)
check "old stub: gets the palette file the app now calls" $([ -f "$c/../ParallaxMissions/Sources/ParallaxMissions/BrandPalette.swift" ] && echo 0 || echo 1)
check "old stub: Assets now there" $([ -f "$c/../ParallaxMissions/Assets/AppIcon.icon/icon.json" ] && [ -f "$c/../ParallaxMissions/Assets/TV/StudioArt.xcassets/Contents.json" ] && echo 0 || echo 1)
sums_after=$(shasum "$c/../ParallaxMissions/README.md" "$c/../ParallaxMissions/Package.swift" "$c/../ParallaxMissions/Sources/ParallaxMissions/ParallaxMissions.swift" | shasum)
check "old stub: files that existed are untouched" $([ "$sums_before" = "$sums_after" ] && echo 0 || echo 1)
before=$(cd "$c/../ParallaxMissions" && find . -type f -print0 | sort -z | xargs -0 shasum | shasum)
out=$("$c/scripts/bootstrap.sh" 2>&1)
after=$(cd "$c/../ParallaxMissions" && find . -type f -print0 | sort -z | xargs -0 shasum | shasum)
check "old stub, again: nothing changed" $([ "$before" = "$after" ] && echo 0 || echo 1)
check "old stub, again: says nothing changed" $([[ "$out" == *"nothing changed"* ]] && echo 0 || echo 1)
# a placeholder file the user deleted on purpose comes back (the stub is the template), but a changed one stays
rm "$c/../ParallaxMissions/Assets/Mac/StudioArt.xcassets/Contents.json"; echo '{"info":{"version":1,"author":"me"}}' > "$c/../ParallaxMissions/Assets/iPad/StudioArt.xcassets/Contents.json"
"$c/scripts/bootstrap.sh" >/dev/null 2>&1
check "old stub: a deleted template file is restored" $([ -f "$c/../ParallaxMissions/Assets/Mac/StudioArt.xcassets/Contents.json" ] && echo 0 || echo 1)
check "old stub: an edited template file is kept" $(grep -q '"author":"me"' "$c/../ParallaxMissions/Assets/iPad/StudioArt.xcassets/Contents.json" && echo 0 || echo 1)

# 7. A fresh clone with nothing else beside it (SSS-401): the stub is still written, then it stops with
# exit 1 and says how to get the engine core. NetrekProtocol comes by URL, so it is never asked for.
c=$(bareclone bare)
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
check "bare: exit 1" $([ "$rc" = 1 ] && echo 0 || echo 1)
check "bare: stub still written" $([ -e "$c/../ParallaxMissions/.parallax-missions-stub" ] && echo 0 || echo 1)
check "bare: names NetrekServerLib" $([[ "$out" == *"../NetrekServerLib is missing"* ]] && echo 0 || echo 1)
# The public engine repo (SSS-404): a fresh clone of the public parallax gets it from the same organisation.
check "bare: names the public engine repo" $([[ "$out" == *"git clone https://github.com/silentspice/NetrekServerLib.git"* ]] && echo 0 || echo 1)
owners=$(grep -o 'github\.com/[A-Za-z0-9_-]*' <<<"$out" | sort -u | tr '\n' ' ')
check "bare: names no GitHub owner but silentspice" $([ "$owners" = "github.com/silentspice " ] && echo 0 || echo 1)
check "bare: never asks for NetrekProtocol" $([[ "$out" != *"NetrekProtocol"* ]] && echo 0 || echo 1)
# Once the engine is there, it passes, with no NetrekProtocol folder anywhere.
mkdir -p "$c/../NetrekServerLib" && touch "$c/../NetrekServerLib/Package.swift"
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
check "engine cloned, no protocol folder: exit 0" $rc
check "engine cloned: one line" $([ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && echo 0 || echo 1)
check "no protocol folder was made" $([ ! -e "$c/../NetrekProtocol" ] && echo 0 || echo 1)

# 8. An engine folder with no Package.swift counts as missing.
c=$(bareclone halfway)
mkdir -p "$c/../NetrekServerLib"
out=$("$c/scripts/bootstrap.sh" 2>&1); rc=$?
check "halfway: exit 1" $([ "$rc" = 1 ] && echo 0 || echo 1)
check "halfway: engine named" $([[ "$out" == *"../NetrekServerLib is missing"* ]] && echo 0 || echo 1)

echo "bootstrap tests: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
