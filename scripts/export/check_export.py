#!/usr/bin/env python3
"""The export check (SSS-401): which files of this repo go public, and that none of them holds closed material.

    python3 -B scripts/export/check_export.py               check the manifest and scan every exported file
    python3 -B scripts/export/check_export.py --list        print the exported files, one per line
    python3 -B scripts/export/check_export.py --structure-only   check the manifest only (no private package needed)
    python3 -B scripts/export/check_export.py --include-untracked  also the files not committed yet (ParallaxCoreTests)
    python3 -B scripts/export/check_export.py --write <dir>  check, then write the exported tree into <dir>
    python3 -B scripts/export/check_export.py --published   check a checkout of the public repo (its CI)

The package pins (SSS-402): the project's own Package.resolved is resolved with the real ParallaxMissions, so it
pins the studio build's packages too, and it stays private (a `keep` rule). The export writes
open-pins/Package.resolved, the pins of the stub layout, in its place. When the repo has a
Package.resolved, the open pins must exist, be valid, be exported nowhere else, name no closed term, and pin
every package exactly as the private file does (no package the private file lacks).

The manifest is scripts/export/manifest.txt. Every file git tracks must match an `export` rule or a `keep`
rule, and not both; a file that matches neither fails the check, so a new file forces a decision. Every rule
must match at least one file. `allow <path> :: <term> :: <whole line>` lets one named term through on one
line of one file, when the line (spaces at its ends dropped) is exactly that text; any other term on the line
still counts, and an allow line that matches nothing fails too. The manifest is exported, so its allow lines
use the hashed form (SSS-337), which names neither the term nor the line: `allow <path> :: sha256:<hex>`, the
first 16 hex digits of sha256(term, a newline, the whole stripped line). It lets through exactly what the plain
form would; a refusal prints the hashed line that would let it through.

The term scan reads every exported file, of any kind (tests, docs, scripts, pictures), with no folder left out:
UTF-16 files by their BOM, UTF-8 text, other files byte by byte, and the text chunks of PNGs (zTXt and
compressed iTXt inflated). Compressed streams inside other formats (PDF, for one) are not inflated.
Ids and titles are matched in their other spellings too: titles in any case with any spaces or line breaks (and the comment marker that starts the next line)
between words, and every multi-part id or title as camelCase, PascalCase, snake_case and kebab-case. A one-word
id is matched only where it is used as an id: quoted, after `=` or `:`, or after `-launchMission`.
The closed terms come from the private ParallaxMissions package beside the repo (or PARALLAXMISSIONS_DIR):
export/closed-terms.txt. The open-source stub has no such file, so with the stub only --structure-only runs.

--published (SSS-404) checks a published copy, as the public repo's CI does: every file must match an export
rule, no file may match a keep rule (the kept files never leave this repo), and when the manifest keeps the
project's Package.resolved (the export writes the open pins there), the copy must have it, readable, pinning only
the open build's packages (OPEN_PIN_IDENTITIES). Keep rules may match nothing; export rules must still match a
file. There is no term scan (the closed terms are private). The open pins in this repo are held to
OPEN_PIN_IDENTITIES too.

Exit codes: 0 all good, 1 something is refused, 2 usage error.
"""

import argparse
import bisect
import hashlib
import json
import os
import shutil
import re
import subprocess
import sys
import zlib


MANIFEST = "scripts/export/manifest.txt"
RESOLVED = "Parallax.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
OPEN_RESOLVED = "open-pins/Package.resolved"
# The packages the open build may pin (SSS-404): the open pins, and a published copy's pins, name no others.
OPEN_PIN_IDENTITIES = {"netrekprotocol", "swift-crypto", "swift-log"}


def glob_regex(pattern):
    """`**` matches across folders, `*` and `?` within one name, a trailing `/` means everything below."""
    if pattern.endswith("/"):
        pattern += "**"
    out = []
    i = 0
    while i < len(pattern):
        c = pattern[i]
        if pattern.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
            continue
        if pattern.startswith("**", i):
            out.append(".*")
            i += 2
            continue
        if c == "*":
            out.append("[^/]*")
        elif c == "?":
            out.append("[^/]")
        else:
            out.append(re.escape(c))
        i += 1
    return re.compile("^" + "".join(out) + "$")


class Manifest:
    def __init__(self, text):
        self.export = []    # (pattern, regex)
        self.keep = []
        self.allow = []     # (path, term, whole stripped line)
        self.hashed = []    # (path, digest): the hashed form, naming neither term nor line
        self.errors = []
        for number, raw in enumerate(text.splitlines(), 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            kind, _, rest = line.partition(" ")
            rest = rest.strip()
            if kind in ("export", "keep") and rest:
                (self.export if kind == "export" else self.keep).append((rest, glob_regex(rest)))
            elif kind == "allow" and rest.count(" :: ") == 1 and HASHED.match(rest.partition(" :: ")[2].strip()):
                path, _, digest = rest.partition(" :: ")
                self.hashed.append((path.strip(), digest.strip()[len("sha256:"):]))
            elif kind == "allow" and rest.count(" :: ") >= 2:
                path, _, more = rest.partition(" :: ")
                term, _, allowed = more.partition(" :: ")
                self.allow.append((path.strip(), term.strip(), allowed.strip()))
            else:
                self.errors.append(f"manifest line {number} is not `export <glob>`, `keep <glob>` "
                                   f"or `allow <path> :: <term> :: <whole line>` "
                                   f"or `allow <path> :: sha256:<16 hex digits>`: {line}")


HASHED = re.compile(r"^sha256:[0-9a-f]{16}$")


def allow_digest(term, line):
    """The hashed allow's digest (SSS-337): the first 16 hex digits of sha256(term, newline, whole line)."""
    return hashlib.sha256(f"{term}\n{line}".encode("utf-8")).hexdigest()[:16]


def spellings(value):
    """The ways a multi-part id or title can be written as a name: camelCase, PascalCase, snake_case, kebab."""
    parts = [p.lower() for p in re.split(r"[-\s_]+", value) if p]
    if len(parts) < 2:
        return []
    camel = parts[0] + "".join(p.capitalize() for p in parts[1:])
    pascal = "".join(p.capitalize() for p in parts)
    return [
        re.compile(r"(?<![A-Za-z0-9])" + re.escape(camel) + r"(?![a-z0-9])"),
        re.compile(r"(?<![A-Z0-9])" + re.escape(pascal) + r"(?![a-z0-9])"),
        re.compile(r"(?<![A-Za-z0-9])" + re.escape("_".join(parts)) + r"(?![A-Za-z0-9])", re.IGNORECASE),
        re.compile(r"(?<![\w-])" + re.escape("-".join(parts)) + r"(?![\w-])", re.IGNORECASE),
    ]


# What may stand between a title's words (SSS-337): spaces, and line breaks, each followed by the comment marker
# that starts the next line (`//`, `///`, `#`, ` * `, `--`, `>`), so a title wrapped inside a comment is found.
# A comment marker in the middle of a line does not join words. Each character can be matched only one way (no
# quantifier inside another over the same characters), so a long run of spaces can't make the scan backtrack.
WORD_GAP = r"(?=[ \t\n\r])[ \t]*(?:\r?\n[ \t]*(?:(?:/{2,}|#+|\*+|--|>+)[ \t]*)?)*"


class Terms:
    """export/closed-terms.txt: `text`, `nocase`, `id` and `title` lines. Each becomes one or more patterns,
    matched over a file's whole text (so a title split across lines is found)."""

    def __init__(self, text):
        self.rules = []     # (shown, [regex, ...])
        self.errors = []
        for number, raw in enumerate(text.splitlines(), 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            kind, _, value = line.partition(" ")
            value = value.strip()
            if not value:
                self.errors.append(f"closed-terms.txt line {number} has no value: {line}")
            elif kind == "text":
                self.rules.append((value, [re.compile(re.escape(value))]))
            elif kind == "nocase":
                self.rules.append((value, [re.compile(re.escape(value), re.IGNORECASE)]))
            elif kind == "id":
                if "-" in value or "_" in value:
                    # A multi-part id is distinctive: found anywhere, in any of its spellings.
                    # As written too, so an id with mixed separators (a-b_c) is found.
                    exact = re.compile(r"(?<![\w-])" + re.escape(value) + r"(?![\w-])")
                    self.rules.append((value, [exact] + spellings(value)))
                else:
                    # A one-word id is an ordinary word too, so it is found only where it is used as an id:
                    # quoted, after = or :, or after -launchMission.
                    v = re.escape(value)
                    self.rules.append((value, [re.compile(r"([\"'`])" + v + r"\1"),
                                               re.compile(r"(?:[=:]|-launchMission)[ \t]*" + v + r"(?![\w-])")]))
            elif kind == "title":
                words = value.split()
                whole = re.compile(r"(?<!\w)" + WORD_GAP.join(re.escape(w) for w in words) + r"(?!\w)", re.IGNORECASE)
                self.rules.append((value, [whole] + spellings(value)))
            else:
                self.errors.append(f"closed-terms.txt line {number} is not text, nocase, id or title: {line}")
        if not self.rules and not self.errors:
            self.errors.append("closed-terms.txt has no terms")


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def png_texts(data):
    """The text of a PNG's tEXt, zTXt and iTXt chunks (zTXt and compressed iTXt inflated)."""
    texts, i = [], len(PNG_SIGNATURE)
    while i + 8 <= len(data):
        length = int.from_bytes(data[i:i + 4], "big")
        kind, body = data[i + 4:i + 8], data[i + 8:i + 8 + length]
        i += 12 + length
        try:
            if kind == b"tEXt":
                texts.append(body.decode("latin-1"))
            elif kind == b"zTXt":
                key, _, rest = body.partition(b"\x00")
                texts.append(key.decode("latin-1") + "\n" + zlib.decompress(rest[1:]).decode("latin-1"))
            elif kind == b"iTXt":
                key, _, rest = body.partition(b"\x00")
                compressed, rest = rest[0], rest[2:]
                _lang, _, rest = rest.partition(b"\x00")
                _translated, _, rest = rest.partition(b"\x00")
                value = zlib.decompress(rest) if compressed else rest
                texts.append(key.decode("latin-1") + "\n" + value.decode("utf-8", "replace"))
        except (zlib.error, IndexError):
            texts.append("")
    return texts


def readable_text(data):
    """What is scanned for a file: UTF-16 (by its BOM) or UTF-8 decoded, else every byte as Latin-1; for a
    PNG, its raw bytes plus the text of its text chunks. Compressed streams in PDFs and other formats are
    not inflated (the tree has no PDF; RTF is plain text and is read as it is)."""
    if data.startswith(b"\xff\xfe") or data.startswith(b"\xfe\xff"):
        return [data.decode("utf-16", "replace")]
    if data.startswith(PNG_SIGNATURE):
        return [data.decode("latin-1")] + png_texts(data)
    try:
        return [data.decode("utf-8")]
    except UnicodeDecodeError:
        return [data.decode("latin-1")]


def tracked_files(repo, untracked=False):
    """The files git tracks; with `untracked`, also the files it would add (not the ones .gitignore keeps out)."""
    args = [os.environ.get("PARALLAX_GIT", "git"), "-C", repo, "ls-files", "-z"] + (["--cached", "--others", "--exclude-standard"] if untracked else [])
    out = subprocess.run(args, capture_output=True, check=True).stdout
    return sorted({p for p in out.decode("utf-8").split("\0") if p and os.path.isfile(os.path.join(repo, p))})


def classify(files, manifest):
    """The exported files, and the problems found."""
    problems = []
    used = set()
    exported = []
    for path in files:
        ex = [p for p, rx in manifest.export if rx.match(path)]
        kp = [p for p, rx in manifest.keep if rx.match(path)]
        used.update(ex)
        used.update(kp)
        if ex and kp:
            problems.append(f"{path}: in both lists (export {ex[0]}, keep {kp[0]})")
        elif not ex and not kp:
            problems.append(f"{path}: not in the manifest; add it to an export or a keep rule")
        elif ex:
            exported.append(path)
    for pattern, _ in manifest.export + manifest.keep:
        if pattern not in used:
            problems.append(f"rule `{pattern}` matches no tracked file; remove it")
    return exported, problems


def classify_published(repo, files, manifest):
    """A published copy: every file exported, none kept, except the open pins written at the project path."""
    problems = []
    used = set()
    for path in files:
        ex = [p for p, rx in manifest.export if rx.match(path)]
        kp = [p for p, rx in manifest.keep if rx.match(path)]
        used.update(ex)
        if path == RESOLVED and kp:
            continue   # the open pins, written here by the export; checked below
        if kp:
            problems.append(f"{path}: matches keep {kp[0]}, so it must not be in a published copy")
        elif not ex:
            problems.append(f"{path}: not in the manifest; add it to an export rule (in the private repo)")
    for pattern, _ in manifest.export:
        if pattern not in used:
            problems.append(f"rule `{pattern}` matches no file; remove it")
    if any(rx.match(RESOLVED) for _, rx in manifest.keep):
        if RESOLVED not in files:
            problems.append(f"{RESOLVED} is missing: a published copy has the open pins there")
        else:
            problems += open_identity_problems(os.path.join(repo, RESOLVED), RESOLVED)
    return problems


def open_identity_problems(path, shown):
    """The problems with pins that should name only the open build's packages."""
    try:
        pins = read_pins(path)
    except (ValueError, KeyError, TypeError, OSError, json.JSONDecodeError) as e:
        return [f"{shown} can't be read: {e}"]
    return [f"{shown}: pins {identity}, which is not an open package ({', '.join(sorted(OPEN_PIN_IDENTITIES))})"
            for identity in sorted(pins) if identity not in OPEN_PIN_IDENTITIES]


def read_pins(path):
    """identity -> (location, state) from a Package.resolved; raises ValueError when it can't be read."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    pins = data.get("pins") if isinstance(data, dict) else None
    if not isinstance(pins, list):
        raise ValueError("no pins list")
    return {p["identity"]: (p.get("location"), p.get("state")) for p in pins}


def check_open_pins(repo, files, exported):
    """The problems with the open pins (SSS-402), and the extra files the export writes: {exported path: source}."""
    if RESOLVED not in files:
        return [], {}
    problems = []
    if RESOLVED in exported:
        problems.append(f"{RESOLVED}: pins the studio build's packages; keep it private (the export writes {OPEN_RESOLVED} there)")
    source = os.path.join(repo, OPEN_RESOLVED)
    if OPEN_RESOLVED not in files:
        problems.append(f"{OPEN_RESOLVED} is missing: the export needs the stub layout's pins for {RESOLVED}")
        return problems, {}
    if OPEN_RESOLVED in exported:
        problems.append(f"{OPEN_RESOLVED}: keep it (the export writes it as {RESOLVED})")
    try:
        open_pins = read_pins(source)
        private_pins = read_pins(os.path.join(repo, RESOLVED))
    except (ValueError, KeyError, TypeError, json.JSONDecodeError) as e:
        problems.append(f"{OPEN_RESOLVED} or {RESOLVED} can't be read: {e}")
        return problems, {}
    if not open_pins:
        problems.append(f"{OPEN_RESOLVED} pins nothing")
    problems += open_identity_problems(source, OPEN_RESOLVED)
    for identity, pin in sorted(open_pins.items()):
        if identity not in private_pins:
            problems.append(f"{OPEN_RESOLVED}: pins {identity}, which {RESOLVED} does not")
        elif private_pins[identity] != pin:
            problems.append(f"{OPEN_RESOLVED}: {identity} differs from {RESOLVED} ({pin} against {private_pins[identity]})")
    return problems, {RESOLVED: OPEN_RESOLVED}


def write_export(repo, out, exported, extra):
    for path in exported:
        dest = os.path.join(out, path)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copy2(os.path.join(repo, path), dest)
    for path, source in extra.items():
        dest = os.path.join(out, path)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copyfile(os.path.join(repo, source), dest)


def missions_dir(repo):
    given = os.environ.get("PARALLAXMISSIONS_DIR")
    return os.path.abspath(given) if given else os.path.join(os.path.dirname(os.path.abspath(repo)), "ParallaxMissions")


def load_terms(repo):
    folder = missions_dir(repo)
    if os.path.exists(os.path.join(folder, ".parallax-missions-stub")):
        return None, [f"{folder} is the open-source stub; the term scan needs the real ParallaxMissions "
                      f"(or run with --structure-only)"]
    path = os.path.join(folder, "export", "closed-terms.txt")
    if not os.path.isfile(path):
        return None, [f"no {path}; the term scan needs the real ParallaxMissions beside the repo "
                      f"(or PARALLAXMISSIONS_DIR), or run with --structure-only"]
    with open(path, encoding="utf-8") as f:
        terms = Terms(f.read())
    return terms, terms.errors


def scan(repo, exported, terms, manifest):
    problems = []
    used_allows = set()
    for path in exported:
        with open(os.path.join(repo, path), "rb") as f:
            texts = readable_text(f.read())
        for text in texts:
            lines = text.split("\n")
            starts, offset = [], 0
            for line in lines:
                starts.append(offset)
                offset += len(line) + 1
            for shown, patterns in terms.rules:
                reported = set()
                for rx in patterns:
                    for m in rx.finditer(text):
                        number = bisect.bisect_right(starts, m.start())
                        if number in reported:
                            continue
                        line = lines[number - 1].strip()
                        if path == MANIFEST and line.startswith("allow ") and f" :: {shown} :: " in line:
                            continue   # an allow line names the term it lets through; other terms on it count
                        allow = next((a for a in manifest.allow
                                      if a[0] == path and a[1] == shown and a[2] == line), None)
                        if allow:
                            used_allows.add(allow)
                            continue
                        hashed = (path, allow_digest(shown, line))
                        if hashed in manifest.hashed:
                            used_allows.add(hashed)
                            continue
                        reported.add(number)
                        problems.append(f"{path}:{number}: names `{shown}`: {line[:120]}"
                                        f" (to let it through: allow {path} :: sha256:{hashed[1]})")
    for allow in manifest.allow:
        if allow not in used_allows:
            problems.append(f"allow `{allow[0]} :: {allow[1]} :: {allow[2]}` lets nothing through; remove it")
    for allow in manifest.hashed:
        if allow not in used_allows:
            problems.append(f"allow `{allow[0]} :: sha256:{allow[1]}` lets nothing through; remove it")
    return problems


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--repo", default=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    parser.add_argument("--list", action="store_true", help="print the exported files")
    parser.add_argument("--structure-only", action="store_true", help="skip the term scan")
    parser.add_argument("--include-untracked", action="store_true",
                        help="also check the files git does not track yet (not the ones .gitignore keeps out)")
    parser.add_argument("--published", action="store_true",
                        help="check a checkout of the public repo: exported files only, no term scan")
    parser.add_argument("--write", metavar="DIR", help="after the check passes, write the exported tree into DIR "
                        "(a new or empty folder)")
    args = parser.parse_args(argv)
    if args.published and (args.write or args.list):
        print("--published checks a published copy; it does not go with --write or --list")
        return 2
    if args.write and os.path.isdir(args.write) and os.listdir(args.write):
        print(f"{args.write} is not empty; give a new or empty folder")
        return 2

    manifest_path = os.path.join(args.repo, MANIFEST)
    if not os.path.isfile(manifest_path):
        print(f"no manifest at {manifest_path}")
        return 1
    with open(manifest_path, encoding="utf-8") as f:
        manifest = Manifest(f.read())
    problems = list(manifest.errors)
    files = tracked_files(args.repo, args.include_untracked)
    if args.published:
        problems += classify_published(args.repo, files, manifest)
        if problems:
            print(f"REFUSED: {len(problems)} problem(s)")
            for p in problems:
                print("  " + p)
            return 1
        print(f"OK: {len(files)} files, a published copy of the export (manifest only).")
        return 0
    exported, found = classify(files, manifest)
    problems += found
    pin_problems, extra = check_open_pins(args.repo, files, exported)
    problems += pin_problems
    if not args.structure_only:
        terms, errors = load_terms(args.repo)
        problems += errors
        if terms and not errors:
            problems += scan(args.repo, exported + sorted(set(extra.values())), terms, manifest)

    if args.list and not problems:
        print("\n".join(sorted(exported + list(extra))))
        return 0
    if args.write and not problems:
        write_export(args.repo, args.write, exported, extra)
    if problems:
        print(f"REFUSED: {len(problems)} problem(s)")
        for p in problems:
            print("  " + p)
        return 1
    scope = "manifest only" if args.structure_only else f"{len(terms.rules)} closed terms"
    count = len(exported) + len(extra)
    written = f" Written to {args.write}." if args.write else ""
    print(f"OK: {count} files to export, checked ({scope}).{written}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
