#!/bin/bash
#
# Run once from a fresh clone: scripts/bootstrap.sh
#
# The App Store build's missions, Skirmish and tutorial live in a private
# package that the project expects at ../ParallaxMissions. Without it this
# script writes a small open-source stand-in there, so the project builds
# and plays online with no missions. With it, the script only says so.
# It never changes a real ../ParallaxMissions. An older open-source stub only gets the template
# files it is missing, so it keeps up with the project; existing files are left alone.
#
# The project also builds the open engine core from the folder beside the clone, ../NetrekServerLib
# (SSS-401). This script does not clone it: if it is missing it says how, and exits 1, after the stub
# is in place. NetrekProtocol comes by URL (Xcode fetches it), so it needs no folder.

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(dirname "$HERE")
TEMPLATE=$HERE/stub-ParallaxMissions
TARGET=$(dirname "$REPO")/ParallaxMissions

if [ ! -e "$TARGET" ]; then
  mkdir -p "$TARGET" || { echo "Could not create ../ParallaxMissions; nothing written."; exit 1; }
  cp -R "$TEMPLATE/." "$TARGET/"
  sed -i.bak "s|PARALLAX_DIR|$(basename "$REPO")|" "$TARGET/Package.swift" && rm "$TARGET/Package.swift.bak"
  echo "Wrote the open-source stub to ../ParallaxMissions: online play only, no missions."
elif [ -e "$TARGET/.parallax-missions-stub" ]; then
  # An older stub may lack files a newer project needs (the placeholder art in Assets/, SSS-393).
  # Rule: copy every template file that is missing from the stub, and never touch one that exists,
  # so edits to the stub stay. Package.swift is never rewritten.
  added=0
  while IFS= read -r -d '' file; do
    rel=${file#"$TEMPLATE"/}
    if [ ! -e "$TARGET/$rel" ]; then
      mkdir -p "$(dirname "$TARGET/$rel")" && cp "$file" "$TARGET/$rel" && added=$((added + 1))
    fi
  done < <(find "$TEMPLATE" -type f -print0)
  if [ "$added" -gt 0 ]; then
    echo "Added $added missing files to the open-source stub in ../ParallaxMissions (files that were there were not touched)."
  else
    echo "../ParallaxMissions is already the open-source stub; nothing changed."
  fi
elif [ -f "$TARGET/Package.swift" ] && [ -d "$TARGET/Sources/ParallaxMissions" ]; then
  echo "../ParallaxMissions is a real checkout; nothing changed."
else
  echo "../ParallaxMissions exists but is not the stub or a package; nothing changed, move it aside and run this again."
  exit 1
fi

# The open engine core, which the project takes from beside the clone.
if [ ! -f "$(dirname "$REPO")/NetrekServerLib/Package.swift" ]; then
  echo "../NetrekServerLib is missing. Clone the engine core beside this repo:"
  echo "  git clone https://github.com/silentspice/NetrekServerLib.git \"$(dirname "$REPO")/NetrekServerLib\""
  exit 1
fi
exit 0
