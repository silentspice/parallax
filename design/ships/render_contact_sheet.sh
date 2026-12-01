#!/bin/sh
# Renders every ship class in every team colour, at in-game size and at 4x,
# from the app's own silhouette code. Usage: render_contact_sheet.sh [out.png]
#
# The silhouettes and the enums compile into one small program, so the
# silhouette file's `import NetrekProtocol` is dropped from a temporary copy
# (ShipArt.swift too; ShipType and Team come from the package's own source files).
set -e
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
pkg="$repo/../NetrekProtocol/Sources/NetrekProtocol/Enumerations"
out=${1:-"$here/ships-contact-sheet.png"}
tmp=$(mktemp -d)
for f in Shared/Views/Brand/ShipSilhouettes.swift Shared/Views/Brand/ShipArtPaths.swift Shared/ShipArt/ShipArt.swift; do
    grep -v "^import NetrekProtocol$" "$repo/$f" > "$tmp/$(basename "$f")"
done
# The classic set loads asset-catalog images, which a command-line tool
# can't; the sheet only draws the Parallax set, so a stub stands in.
cat > "$tmp/ClassicStub.swift" <<'SWIFT'
import CoreGraphics
struct ClassicShipArt: ShipArtProvider {
    func sprites() -> [(key: String, image: CGImage?)] { [] }
    func rotatesWithHeading(_ ship: ShipType) -> Bool { ship != .starbase }
}
SWIFT
xcrun swiftc -O -o "$tmp/contact-sheet" \
    "$here/ContactSheet/main.swift" \
    "$tmp/ShipSilhouettes.swift" "$tmp/ShipArtPaths.swift" "$tmp/ShipArt.swift" "$tmp/ClassicStub.swift" \
    "$pkg/ShipType.swift" \
    "$pkg/Team.swift"
"$tmp/contact-sheet" "$out"
