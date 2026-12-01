#!/usr/bin/env python3
"""Write Shared/Views/OpenSourceNotices.swift from the licences that ship in the app.

The app is a fork of Darrell Root's MIT-licensed Swift Netrek client, its
NetrekServerLib engine comes from his Swift Netrek server, and it links
swift-crypto and swift-log (Apache 2.0). MIT asks for the copyright and permission notice in every copy;
Apache 2.0 asks for the licence text and each package's NOTICE. The Credits
screen shows all of it on every platform. Packages that only the studio's build
links bring their own notices through the provider's packageNotices (SSS-402).

Run it again after a package update:

    python3 scripts/gen_open_source_notices.py \
        ~/Library/Developer/Xcode/DerivedData/Parallax-*/SourcePackages/checkouts
"""
import os
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "Shared", "Views", "OpenSourceNotices.swift")

# (display name, URL, where, licence file, notice kind).
# where: None for this repo, "../NetrekServerLib" for the engine core beside it (NETREKSERVERLIB_DIR overrides),
# else a folder under the checkouts given on the command line.
# Darrell Root's original client and server notices are kept verbatim in scripts/licenses/: this repo's LICENSE
# and NetrekServerLib's carry his line and a second 2026 line, so their own notices are listed separately.
# notice kind: None (a licence file), "mit" (only the MIT text at the top of a LICENSE with notes after it), or
# the headings of the code blocks a README or NOTICE quotes notices in ("quoted").
COW_HEADINGS = ("COW's `copyright.h`:", "COW's `copyright2.h`:")
VANILLA_HEADINGS = ("`include/copyright.h`:", "`include/copyright2.h`:")
PACKAGES = [
    # This repo's own MIT notice (SSS-404): only the MIT text at the top of LICENSE, not the notes below it.
    ("Parallax", "https://github.com/silentspice/parallax", None, "LICENSE", "mit"),
    ("Swift Netrek", "https://github.com/darrellroot/Netrek-SwiftUI", None,
     "scripts/licenses/darrellroot-mit.txt", None),
    ("Swift Netrek Server", "https://github.com/darrellroot/netrek-server-swift", None,
     "scripts/licenses/darrellroot-mit.txt", None),
    ("NetrekProtocol", "https://github.com/silentspice/NetrekProtocol", "NetrekProtocol", "LICENSE", None),
    ("NetrekServerLib", "https://github.com/silentspice/NetrekServerLib", "../NetrekServerLib", "LICENSE", "mit"),
    # COW's copyright.h and copyright2.h, which NetrekProtocol's RCD code carries (SSS-289), from its README.
    ("COW Netrek client", "https://github.com/quozl/netrek-client-cow", "NetrekProtocol", "README.md", COW_HEADINGS),
    # The classic server's, which the engine carries as a precaution (SSS-404), from its NOTICE.md.
    ("Netrek Vanilla server", "https://github.com/quozl/netrek-server", "../NetrekServerLib", "NOTICE.md",
     VANILLA_HEADINGS),
    ("SwiftCrypto", "https://github.com/apple/swift-crypto", "swift-crypto", "LICENSE.txt", "NOTICE.txt"),
    ("SwiftLog", "https://github.com/apple/swift-log", "swift-log", "LICENSE.txt", "NOTICE.txt"),
]


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read().strip("\n")


def mit_block(text):
    """The MIT text at the top of a LICENSE that has notes after it: up to and including "SOFTWARE."."""
    lines = text.split("\n")
    end = lines.index("SOFTWARE.")
    return "\n".join(lines[:end + 1])


def quoted_notices(readme, headings):
    """copyright.h and copyright2.h, as a README or NOTICE quotes them in the code blocks after these headings."""
    blocks = []
    for heading in headings:
        start = readme.index(heading)
        open_fence = readme.index("```\n", start) + 4
        close_fence = readme.index("\n```", open_fence)
        # Lines' trailing spaces dropped (SwiftLint's trailing_whitespace); the words are as written.
        blocks.append("\n".join(line.rstrip() for line in readme[open_fence:close_fence].split("\n")))
    return ("copyright.h:\n\n" + blocks[0] + "\n\ncopyright2.h:\n\n" + blocks[1])


def swift_string(text):
    # Raw multi-line literal, so backslashes and quotes in licence text stay as written.
    assert '"""#' not in text
    return '#"""\n' + text + '\n"""#'


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    checkouts = sys.argv[1]
    entries = []
    apache_text = None
    for name, url, folder, licence_file, notice_file in PACKAGES:
        if folder is None:
            base = REPO
        elif folder == "../NetrekServerLib":
            base = os.environ.get("NETREKSERVERLIB_DIR") or os.path.join(os.path.dirname(REPO), "NetrekServerLib")
        else:
            base = os.path.join(checkouts, folder)
        licence = read(os.path.join(base, licence_file))
        if isinstance(notice_file, tuple):
            entries.append((name, url, "copyright.h and copyright2.h", quoted_notices(licence, notice_file)))
            continue
        if notice_file == "mit":
            licence = mit_block(licence)
        if "Apache License" in licence:
            apache_text = apache_text or licence
            text = read(os.path.join(base, notice_file)) if notice_file else ""
            kind = "Apache License 2.0"
        else:
            text = licence   # MIT: the copyright line and permission notice together
            kind = "MIT License"
        entries.append((name, url, kind, text))

    lines = [
        "//",
        "//  OpenSourceNotices.swift",
        "//  Parallax",
        "//",
        "//  Generated by scripts/gen_open_source_notices.py. Don't edit by hand.",
        "//",
        "",
        "struct OpenSourceNotice: Hashable {",
        "    let name: String",
        "    let url: String",
        "    let license: String",
        "    /// The MIT copyright and permission notice, or the package's Apache NOTICE file.",
        "    let text: String",
        "}",
        "",
        "enum OpenSourceNotices {",
        "    static let all: [OpenSourceNotice] = [",
    ]
    for name, url, kind, text in entries:
        lines += [
            f'        OpenSourceNotice(name: "{name}", url: "{url}", license: "{kind}", text: '
            + swift_string(text).replace("\n", "\n") + "),",
        ]
    lines += ["    ]", ""]
    if apache_text:
        lines += ["    static let apacheLicense = " + swift_string(apache_text), ""]
    lines += ["}", ""]
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"wrote {OUT} ({len(entries)} packages)")


if __name__ == "__main__":
    main()
