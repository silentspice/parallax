#!/usr/bin/env python3
"""Tests for check_export.py (SSS-401), on small git repos made in a temp folder.

Run: python3 -B scripts/export/test_check_export.py
"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "check_export.py")

TERMS = """\
# a comment
text QA8F-TEAM
text example-studio.com
nocase 12AB34
id zz-first-hop
id bastion
title Silver Gate
title Keepwall
"""


class Fixture:
    """A repo (with a manifest) and a ParallaxMissions folder beside it."""

    def __init__(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        self.repo = os.path.join(self.root, "parallax")
        self.missions = os.path.join(self.root, "ParallaxMissions")
        os.makedirs(self.repo)
        os.makedirs(os.path.join(self.missions, "export"))
        subprocess.run(["git", "init", "-q", self.repo], check=True)
        self.terms(TERMS)

    def write(self, path, body, mode="w"):
        full = os.path.join(self.repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, mode) as f:
            f.write(body)
        subprocess.run(["git", "-C", self.repo, "add", path], check=True)

    def manifest(self, body):
        self.write("scripts/export/manifest.txt", body)

    def terms(self, body):
        with open(os.path.join(self.missions, "export", "closed-terms.txt"), "w") as f:
            f.write(body)

    def run(self, *args):
        env = dict(os.environ)
        env.pop("PARALLAXMISSIONS_DIR", None)
        return subprocess.run([sys.executable, "-B", SCRIPT, "--repo", self.repo, *args],
                              capture_output=True, text=True, env=env)


BASE_MANIFEST = """\
export scripts/export/manifest.txt
export Shared/**
export Tests/**
keep Private/**
"""


class ManifestTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.manifest(BASE_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "QA8F-TEAM is ours\n")

    def test_a_clean_tree_passes(self):
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_a_file_in_no_rule_fails_and_is_named(self):
        self.f.write("NewFolder/new.swift", "let n = 1\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("NewFolder/new.swift", r.stdout)
        self.assertIn("not in the manifest", r.stdout)

    def test_a_file_in_both_lists_fails(self):
        self.f.write("Shared/Secret.swift", "let s = 1\n")
        self.f.manifest(BASE_MANIFEST + "keep Shared/Secret.swift\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("Shared/Secret.swift", r.stdout)
        self.assertIn("both", r.stdout)

    def test_a_rule_that_matches_nothing_fails(self):
        self.f.manifest(BASE_MANIFEST + "export Gone/**\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("Gone/**", r.stdout)

    def test_an_unknown_line_fails(self):
        self.f.manifest(BASE_MANIFEST + "include Shared/**\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("include Shared/**", r.stdout)

    def test_list_prints_exactly_the_exported_files(self):
        r = self.f.run("--list", "--structure-only")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(r.stdout.split(), ["Shared/A.swift", "Tests/ATests.swift", "scripts/export/manifest.txt"])

    def test_untracked_files_are_not_exported(self):
        with open(os.path.join(self.f.repo, "Shared", "untracked.swift"), "w") as f:
            f.write("QA8F-TEAM\n")
        r = self.f.run("--list")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertNotIn("untracked", r.stdout)

    def test_a_star_does_not_cross_folders(self):
        self.f.manifest("export scripts/export/manifest.txt\nexport Shared/*\nexport Tests/**\nkeep Private/**\n")
        self.f.write("Shared/Deep/B.swift", "let b = 1\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("Shared/Deep/B.swift", r.stdout)


class TermScanTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.manifest(BASE_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "QA8F-TEAM is ours, and so is Silver Gate\n")

    def assertFlags(self, path, body, word, mode="w"):
        self.f.write(path, body, mode)
        r = self.f.run()
        self.assertEqual(r.returncode, 1, f"{path} should be refused: {r.stdout}")
        self.assertIn(path, r.stdout)
        self.assertIn(word, r.stdout)

    def assertPasses(self, path, body):
        self.f.write(path, body)
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_a_kept_file_may_hold_closed_terms(self):
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_tests_are_scanned_too(self):
        self.assertFlags("Tests/StudioTests.swift", 'let team = "QA8F-TEAM"\n', "QA8F-TEAM")

    def test_docs_are_scanned_too(self):
        self.assertFlags("Shared/README.md", "Write to us at example-studio.com\n", "example-studio.com")

    def test_files_with_no_extension_are_scanned(self):
        self.assertFlags("Shared/SUPPORT", "example-studio.com\n", "example-studio.com")

    def test_binary_files_are_scanned(self):
        self.assertFlags("Shared/pic.png", b"\x89PNG\x00\x01QA8F-TEAM\x00", "QA8F-TEAM", mode="wb")

    def test_nocase_terms_match_any_case(self):
        self.assertFlags("Shared/Colour.swift", "let navy = 0x12ab34\n", "12AB34")

    def test_a_hyphenated_mission_id_is_found_anywhere(self):
        self.assertFlags("Shared/notes.md", "Launch with -launchMission zz-first-hop to see it\n", "zz-first-hop")

    def test_a_hyphenated_id_inside_a_longer_name_is_not_flagged(self):
        self.assertPasses("Shared/notes.md", "the zz-first-hop-old flag and xzz-first-hop\n")

    def test_a_one_word_mission_id_is_found_when_quoted(self):
        self.assertFlags("Tests/IDTests.swift", 'let id = "bastion"\n', "bastion")

    def test_a_one_word_mission_id_in_prose_is_not_flagged(self):
        self.assertPasses("Shared/notes.md", "Robots bastion their home planet.\n")

    def test_a_title_is_found_as_whole_words(self):
        self.assertFlags("Shared/B.swift", "// Next is Silver Gate.\n", "Silver Gate")
        self.f.write("Shared/B.swift", "// a Keepwalled wall, keepwalls\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_an_allow_line_lets_one_line_through(self):
        self.f.write("Shared/Badge.swift", 'case .x: return "Silver Gate"\n')
        self.f.manifest(BASE_MANIFEST + 'allow Shared/Badge.swift :: Silver Gate :: case .x: return "Silver Gate"\n')
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_an_allow_line_covers_only_its_own_line(self):
        self.f.write("Shared/Badge.swift", 'case .x: return "Silver Gate"\nlet y = "Silver Gate"\n')
        self.f.manifest(BASE_MANIFEST + 'allow Shared/Badge.swift :: Silver Gate :: case .x: return "Silver Gate"\n')
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn('let y = "Silver Gate"', r.stdout)

    def test_an_allow_line_that_is_not_used_fails(self):
        self.f.manifest(BASE_MANIFEST + "allow Shared/A.swift :: Silver Gate :: no such line\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("no such line", r.stdout)

    def test_the_manifest_itself_is_scanned(self):
        self.f.manifest(BASE_MANIFEST + "# QA8F-TEAM\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("manifest.txt", r.stdout)


class SpellingTests(unittest.TestCase):
    """SSS-401 review: the spellings a closed id or title can take in code, docs and flags."""

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.manifest(BASE_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "x\n")

    def flagged(self, body, path="Shared/Doc.md"):
        self.f.write(path, body)
        r = self.f.run()
        self.f.write(path, "nothing\n")
        return r.returncode == 1 and path in r.stdout, r.stdout

    def assertFlagged(self, body):
        ok, out = self.flagged(body)
        self.assertTrue(ok, f"not refused: {body!r}\n{out}")

    def assertClean(self, body):
        ok, out = self.flagged(body)
        self.assertFalse(ok, f"refused but should pass: {body!r}\n{out}")

    def test_a_one_word_id_after_an_equals_sign(self):
        self.assertFlagged("use `mission_completed` with mission_id = bastion\n")
        self.assertFlagged("mission_id=bastion\n")

    def test_a_one_word_id_after_a_colon(self):
        self.assertFlagged("- id: bastion\n")

    def test_a_one_word_id_after_launch_mission(self):
        self.assertFlagged("Launch with -launchMission bastion -refitTest\n")

    def test_a_one_word_id_in_backticks(self):
        self.assertFlagged("The first is `bastion`.\n")

    def test_a_one_word_id_as_an_ordinary_word_still_passes(self):
        self.assertClean("Robots bastion their home planet, and a bastion holds.\n")

    def test_a_title_in_capitals(self):
        self.assertFlagged("NEXT IS SILVER GATE\n")

    def test_a_title_in_lower_case(self):
        self.assertFlagged("next is silver gate\n")

    def test_a_title_split_across_two_lines(self):
        self.assertFlagged("the first paid mission is Silver\n    Gate, which opens\n")

    def test_a_title_split_across_a_comment_line_break(self):
        # SSS-337: a doc comment wrapped between a title's words hid it from the scan.
        self.assertFlagged("    /// the hint on Silver\n    /// Gate's briefing\n")
        self.assertFlagged("// the hint on Silver\n// Gate's briefing\n")
        self.assertFlagged("# the hint on Silver\n#   Gate's briefing\n")
        self.assertFlagged("/* the hint on Silver\n * Gate's briefing */\n")

    def test_a_comment_marker_inside_a_line_does_not_join_words(self):
        self.assertClean("Silver // Gate\n")

    def test_a_long_run_of_spaces_after_a_title_word_is_quick(self):
        import time
        start = time.monotonic()
        self.assertClean("Silver" + " " * 40 + "x\n" + "Silver" + "\n    " * 30 + "x\n")
        self.assertLess(time.monotonic() - start, 5)

    def test_a_title_in_camel_pascal_snake_and_kebab_case(self):
        for form in ["silverGate", "SilverGate", "silver_gate", "SILVER_GATE", "silver-gate", "case silverGate", "isSilverGateDone"]:
            self.assertFlagged(f"let x = {form}\n")

    def test_an_id_in_camel_pascal_and_snake_case(self):
        for form in ["zzFirstHop", "ZzFirstHop", "zz_first_hop", "ZZ_FIRST_HOP", "case zzFirstHop"]:
            self.assertFlagged(f"let x = {form}\n")

    def test_a_one_word_title_in_any_case_as_a_whole_word(self):
        self.assertFlagged("the KEEPWALL mission\n")
        self.assertClean("Keepwalled and keepwalls are other words\n")

    def test_an_id_written_with_mixed_separators_is_found_as_written(self):
        self.f.terms(TERMS + "id zz-mixed_name\n")
        self.assertFlagged("let x = zz-mixed_name\n")

    def test_a_camel_form_after_an_underscore(self):
        self.assertFlagged("private var _silverGate = 0\n")
        self.assertFlagged("let _zzFirstHop = 1\n")

    def test_words_that_only_contain_a_form_pass(self):
        self.assertClean("silvergates and zzfirsthopper\n")


class AllowTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "x\n")

    def test_the_allow_text_must_be_the_whole_line(self):
        self.f.write("Shared/Badge.swift", '    case .x: return "Silver Gate" // and more\n')
        self.f.manifest(BASE_MANIFEST + 'allow Shared/Badge.swift :: Silver Gate :: case .x: return "Silver Gate"\n')
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("// and more", r.stdout)

    def test_surrounding_spaces_are_ignored(self):
        self.f.write("Shared/Badge.swift", '        case .x: return "Silver Gate"   \n')
        self.f.manifest(BASE_MANIFEST + 'allow Shared/Badge.swift :: Silver Gate :: case .x: return "Silver Gate"\n')
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_only_the_named_term_is_let_through(self):
        self.f.write("Shared/Badge.swift", 'case .x: return "Silver Gate" + "bastion"\n')
        self.f.manifest(BASE_MANIFEST + 'allow Shared/Badge.swift :: Silver Gate :: case .x: return "Silver Gate" + "bastion"\n')
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("bastion", r.stdout)
        self.assertNotIn("names `Silver Gate`", r.stdout)

    def test_an_allow_line_without_a_term_is_refused(self):
        self.f.write("Shared/Badge.swift", 'case .x: return "Silver Gate"\n')
        self.f.manifest(BASE_MANIFEST + 'allow Shared/Badge.swift :: case .x: return "Silver Gate"\n')
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("manifest line", r.stdout)

    def test_the_manifests_own_allow_lines_are_scanned_for_other_terms(self):
        self.f.write("Shared/Badge.swift", 'case .x: return "Silver Gate"\n')
        self.f.manifest(BASE_MANIFEST + 'allow Shared/Badge.swift :: Silver Gate :: case .x: return "Silver Gate"\n'
                        + '# see QA8F-TEAM\n'
                        + 'allow Shared/A.swift :: Silver Gate :: QA8F-TEAM\n')
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("manifest.txt", r.stdout)
        self.assertIn("QA8F-TEAM", r.stdout)


def hashed_allow(path, term, line):
    """The hashed allow line (SSS-337), worked out here independently of the script."""
    import hashlib
    digest = hashlib.sha256(f"{term}\n{line}".encode("utf-8")).hexdigest()[:16]
    return f"allow {path} :: sha256:{digest}\n"


class HashedAllowTests(unittest.TestCase):
    """SSS-337: the manifest is exported, so its allow lines can name neither the term nor the line. The hashed
    form `allow <path> :: sha256:<first 16 hex of sha256(term + newline + whole line)>` behaves like the plain one."""

    LINE = 'case .x: return "Silver Gate"'

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "x\n")

    def test_a_hashed_allow_lets_one_line_through(self):
        self.f.write("Shared/Badge.swift", "    " + self.LINE + "  \n")
        self.f.manifest(BASE_MANIFEST + hashed_allow("Shared/Badge.swift", "Silver Gate", self.LINE))
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_a_hashed_allow_covers_only_its_own_line(self):
        self.f.write("Shared/Badge.swift", self.LINE + '\nlet y = "Silver Gate"\n')
        self.f.manifest(BASE_MANIFEST + hashed_allow("Shared/Badge.swift", "Silver Gate", self.LINE))
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn('let y = "Silver Gate"', r.stdout)

    def test_a_hashed_allow_covers_only_its_own_file(self):
        self.f.write("Shared/Other.swift", self.LINE + "\n")
        self.f.write("Shared/Badge.swift", self.LINE + "\n")
        self.f.manifest(BASE_MANIFEST + hashed_allow("Shared/Badge.swift", "Silver Gate", self.LINE))
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("Shared/Other.swift", r.stdout)

    def test_a_hashed_allow_lets_only_its_term_through(self):
        line = 'case .x: return "Silver Gate" + "bastion"'
        self.f.write("Shared/Badge.swift", line + "\n")
        self.f.manifest(BASE_MANIFEST + hashed_allow("Shared/Badge.swift", "Silver Gate", line))
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("names `bastion`", r.stdout)
        self.assertNotIn("names `Silver Gate`", r.stdout)

    def test_an_unused_hashed_allow_fails(self):
        self.f.manifest(BASE_MANIFEST + hashed_allow("Shared/A.swift", "Silver Gate", "no such line"))
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("lets nothing through", r.stdout)

    def test_a_malformed_hash_is_refused(self):
        self.f.manifest(BASE_MANIFEST + "allow Shared/A.swift :: sha256:xyz\n")
        r = self.f.run("--structure-only")
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("manifest line", r.stdout)

    def test_a_refusal_shows_the_hashed_allow_that_would_let_it_through(self):
        self.f.write("Shared/Badge.swift", "  " + self.LINE + "\n")
        self.f.manifest(BASE_MANIFEST)
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn(hashed_allow("Shared/Badge.swift", "Silver Gate", self.LINE).strip(), r.stdout)


class DecodingTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.manifest(BASE_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "x\n")

    def assertRefused(self, path, data):
        self.f.write(path, data, mode="wb")
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn(path, r.stdout)

    def test_utf16_with_a_bom_is_decoded(self):
        self.assertRefused("Shared/Strings.strings", b"\xff\xfe" + "\"k\" = \"Silver Gate\";\n".encode("utf-16-le"))

    def test_utf16_big_endian_with_a_bom_is_decoded(self):
        self.assertRefused("Shared/Big.strings", b"\xfe\xff" + "QA8F-TEAM\n".encode("utf-16-be"))

    @staticmethod
    def png(chunks):
        import struct
        import zlib
        out = b"\x89PNG\r\n\x1a\n"
        for kind, data in chunks:
            out += struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
        return out

    def test_a_png_tEXt_chunk_is_read(self):
        self.assertRefused("Shared/t.png", self.png([(b"tEXt", b"Comment\x00made for Silver Gate")]))

    def test_a_png_zTXt_chunk_is_decompressed(self):
        import zlib
        self.assertRefused("Shared/z.png", self.png([(b"zTXt", b"Comment\x00\x00" + zlib.compress(b"QA8F-TEAM"))]))

    def test_a_png_iTXt_chunk_compressed_or_not_is_read(self):
        import zlib
        self.assertRefused("Shared/i1.png", self.png([(b"iTXt", b"Title\x00\x00\x00en\x00Title\x00Silver Gate")]))
        self.f.write("Shared/i1.png", b"plain", mode="wb")
        self.assertRefused("Shared/i2.png", self.png([(b"iTXt", b"Title\x00\x01\x00\x00\x00" + zlib.compress(b"QA8F-TEAM"))]))


class UntrackedTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.manifest(BASE_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "x\n")

    def untracked(self, path, body):
        full = os.path.join(self.f.repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as f:
            f.write(body)

    def test_an_untracked_file_with_a_closed_term_is_refused(self):
        self.untracked("Shared/New.swift", 'let team = "QA8F-TEAM"\n')
        self.assertEqual(self.f.run().returncode, 0, "without the flag only tracked files count")
        r = self.f.run("--include-untracked")
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("Shared/New.swift", r.stdout)

    def test_an_untracked_file_in_no_rule_is_refused(self):
        self.untracked("Elsewhere/New.swift", "let n = 1\n")
        r = self.f.run("--include-untracked")
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("Elsewhere/New.swift", r.stdout)

    def test_swiftpm_build_output_is_not_read(self):
        # The repo's own .gitignore keeps SwiftPM's folders out, so --include-untracked never reads them.
        import shutil
        shutil.copy(os.path.join(os.path.dirname(os.path.dirname(HERE)), ".gitignore"), os.path.join(self.f.repo, ".gitignore"))
        subprocess.run(["git", "-C", self.f.repo, "add", ".gitignore"], check=True)
        self.f.manifest(BASE_MANIFEST + "export .gitignore\n")
        self.untracked("Packages/SinglePlayerAPI/.build/debug/out.json", '"QA8F-TEAM"\n')
        self.untracked("Packages/SinglePlayerAPI/.swiftpm/xcode/x.json", '"QA8F-TEAM"\n')
        self.untracked(".build/out.txt", "QA8F-TEAM\n")
        r = self.f.run("--include-untracked")
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_ignored_files_are_not_read(self):
        self.f.write(".gitignore", "build/\n")
        self.f.manifest(BASE_MANIFEST + "export .gitignore\n")
        self.untracked("build/out.txt", "QA8F-TEAM\n")
        r = self.f.run("--include-untracked")
        self.assertEqual(r.returncode, 0, r.stdout)


class GitPathTests(unittest.TestCase):
    def test_PARALLAX_GIT_names_the_git_to_run(self):
        # The sandboxed test host can't run /usr/bin/git (an xcrun shim), so ExportCheckTests passes Xcode's own.
        f = Fixture()
        self.addCleanup(f.tmp.cleanup)
        f.manifest(BASE_MANIFEST)
        f.write("Shared/A.swift", "let a = 1\n")
        f.write("Tests/ATests.swift", "let t = 1\n")
        f.write("Private/notes.md", "x\n")
        log = os.path.join(f.root, "git.log")
        wrapper = os.path.join(f.root, "fake-git")
        with open(wrapper, "w") as w:
            w.write(f"#!/bin/sh\necho called >> {log}\nexec git \"$@\"\n")
        os.chmod(wrapper, 0o755)
        env = dict(os.environ, PARALLAX_GIT=wrapper)
        env.pop("PARALLAXMISSIONS_DIR", None)
        r = subprocess.run([sys.executable, "-B", SCRIPT, "--repo", f.repo], capture_output=True, text=True, env=env)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(os.path.exists(log), "the git named by PARALLAX_GIT was run")


class ClosedTermsSourceTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.manifest(BASE_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "x\n")

    def test_without_the_terms_file_the_scan_fails(self):
        os.remove(os.path.join(self.f.missions, "export", "closed-terms.txt"))
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("closed-terms.txt", r.stdout)

    def test_the_stub_is_refused_for_the_term_scan(self):
        open(os.path.join(self.f.missions, ".parallax-missions-stub"), "w").close()
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("stub", r.stdout)

    def test_structure_only_needs_no_terms(self):
        os.remove(os.path.join(self.f.missions, "export", "closed-terms.txt"))
        r = self.f.run("--structure-only")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_an_empty_terms_file_is_refused(self):
        self.f.terms("# nothing\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("no terms", r.stdout)

    def test_an_unknown_term_kind_is_refused(self):
        self.f.terms(TERMS + "word something\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("word something", r.stdout)


RESOLVED = "Parallax.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
OPEN_RESOLVED = "open-pins/Package.resolved"


def resolved(*pins, origin="aa11"):
    """A Package.resolved with these (identity, location, revision, version) pins."""
    import json
    return json.dumps({"originHash": origin, "pins": [
        {"identity": i, "kind": "remoteSourceControl", "location": loc, "state": {"revision": rev, "version": ver}}
        for i, loc, rev, ver in pins], "version": 3}, indent=2) + "\n"


PROTOCOL = ("netrekprotocol", "https://example.org/NetrekProtocol.git", "r1", "0.4.2")
LOG = ("swift-log", "https://example.org/swift-log.git", "r2", "1.16.2")
STUDIO_KIT = ("examplekit", "https://example.org/ExampleKit", "r3", "2.0.0")

RESOLVED_MANIFEST = BASE_MANIFEST + f"keep {RESOLVED}\nkeep {OPEN_RESOLVED}\n"


class OpenPinsTests(unittest.TestCase):
    """The private Package.resolved stays private (it pins the studio build's packages); the export writes
    the open pins (SSS-402), which must exist, name no closed term and agree with the private pins."""

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        self.f.terms(TERMS + "nocase examplekit\n")
        self.f.manifest(RESOLVED_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write("Private/notes.md", "private\n")
        self.f.write(RESOLVED, resolved(PROTOCOL, LOG, STUDIO_KIT))
        self.f.write(OPEN_RESOLVED, resolved(PROTOCOL, LOG, origin="bb22"))

    def test_matching_open_pins_pass(self):
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_list_shows_the_open_pins_at_the_project_path(self):
        r = self.f.run("--list")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn(RESOLVED, r.stdout.split())
        self.assertNotIn(OPEN_RESOLVED, r.stdout.split())

    def test_missing_open_pins_are_refused(self):
        os.remove(os.path.join(self.f.repo, OPEN_RESOLVED))
        subprocess.run(["git", "-C", self.f.repo, "rm", "-q", "--cached", OPEN_RESOLVED], check=True)
        self.f.manifest(BASE_MANIFEST + f"keep {RESOLVED}\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn(OPEN_RESOLVED, r.stdout)

    def test_open_pins_naming_a_closed_term_are_refused(self):
        self.f.write(OPEN_RESOLVED, resolved(PROTOCOL, LOG, STUDIO_KIT))
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("examplekit", r.stdout)

    def test_an_open_pin_that_differs_from_the_private_one_is_refused(self):
        self.f.write(OPEN_RESOLVED, resolved(PROTOCOL, ("swift-log", LOG[1], "r9", "1.16.3")))
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("swift-log", r.stdout)
        self.assertIn("differs", r.stdout)

    def test_an_open_pin_the_private_file_lacks_is_refused(self):
        self.f.write(OPEN_RESOLVED, resolved(PROTOCOL, LOG, ("other", "https://example.org/other", "r4", "1.0.0")))
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("other", r.stdout)

    def test_an_open_pin_outside_the_open_packages_is_refused(self):
        # Even one the private file pins the same way: the open pins name only the open build's packages.
        self.f.write(RESOLVED, resolved(PROTOCOL, LOG, STUDIO_KIT))
        self.f.write(OPEN_RESOLVED, resolved(PROTOCOL, LOG, STUDIO_KIT))
        self.f.terms(TERMS)
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("examplekit", r.stdout)
        self.assertIn("not an open package", r.stdout)

    def test_open_pins_that_are_not_json_are_refused(self):
        self.f.write(OPEN_RESOLVED, "{ not json\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn(OPEN_RESOLVED, r.stdout)

    def test_the_private_file_must_not_be_exported_as_it_is(self):
        self.f.manifest(BASE_MANIFEST + f"export {RESOLVED}\nkeep {OPEN_RESOLVED}\n")
        r = self.f.run("--structure-only")
        self.assertEqual(r.returncode, 1)
        self.assertIn(RESOLVED, r.stdout)

    def test_write_copies_the_export_and_puts_the_open_pins_in_place(self):
        out = os.path.join(self.f.root, "out")
        r = self.f.run("--write", out)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        with open(os.path.join(out, RESOLVED)) as f:
            self.assertEqual(f.read(), resolved(PROTOCOL, LOG, origin="bb22"))
        self.assertTrue(os.path.isfile(os.path.join(out, "Shared/A.swift")))
        self.assertFalse(os.path.exists(os.path.join(out, "Private/notes.md")))
        self.assertFalse(os.path.exists(os.path.join(out, OPEN_RESOLVED)))

    def test_write_refuses_a_folder_that_is_not_empty(self):
        out = os.path.join(self.f.root, "out")
        os.makedirs(out)
        with open(os.path.join(out, "x"), "w") as f:
            f.write("x")
        r = self.f.run("--write", out)
        self.assertEqual(r.returncode, 2)

    def test_write_writes_nothing_when_the_check_fails(self):
        self.f.write("Shared/B.swift", "QA8F-TEAM\n")
        out = os.path.join(self.f.root, "out")
        r = self.f.run("--write", out)
        self.assertEqual(r.returncode, 1)
        self.assertFalse(os.path.exists(out))


class PublishedTests(unittest.TestCase):
    """--published (SSS-404) checks a checkout of the public repo, as its CI does: what the export wrote, and
    nothing else. The kept files are not there, so keep rules may match nothing, and the project's
    Package.resolved is the open pins the export wrote."""

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)
        # The public copy: the exported files and the pins written at the project path, no kept files.
        self.f.manifest(RESOLVED_MANIFEST)
        self.f.write("Shared/A.swift", "let a = 1\n")
        self.f.write("Tests/ATests.swift", "let t = 1\n")
        self.f.write(RESOLVED, resolved(PROTOCOL, LOG, origin="bb22"))

    def test_a_published_copy_passes(self):
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("published copy", r.stdout)

    def test_the_ordinary_check_refuses_the_published_copy(self):
        # Without the flag the copy looks like a private repo that lost its open pins.
        self.assertEqual(self.f.run("--structure-only").returncode, 1)

    def test_a_new_file_in_no_rule_fails(self):
        self.f.write("Extra/New.swift", "let n = 1\n")
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 1)
        self.assertIn("Extra/New.swift", r.stdout)

    def test_a_kept_file_in_the_public_copy_fails(self):
        self.f.write("Private/notes.md", "private\n")
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 1)
        self.assertIn("Private/notes.md", r.stdout)

    def test_the_open_pins_file_itself_is_not_published(self):
        self.f.write(OPEN_RESOLVED, resolved(PROTOCOL, LOG, origin="bb22"))
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 1)
        self.assertIn(OPEN_RESOLVED, r.stdout)

    def test_an_export_rule_that_matches_nothing_still_fails(self):
        self.f.manifest(RESOLVED_MANIFEST + "export Docs/**\n")
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 1)
        self.assertIn("Docs/**", r.stdout)

    def test_published_reads_untracked_files_too(self):
        with open(os.path.join(self.f.repo, "Loose.swift"), "w") as fh:
            fh.write("let l = 1\n")
        r = self.f.run("--published", "--include-untracked")
        self.assertEqual(r.returncode, 1)
        self.assertIn("Loose.swift", r.stdout)

    def test_published_needs_no_closed_terms(self):
        shutil.rmtree(self.f.missions)
        self.assertEqual(self.f.run("--published").returncode, 0)

    def test_the_pins_must_be_in_a_published_copy(self):
        os.remove(os.path.join(self.f.repo, RESOLVED))
        subprocess.run(["git", "-C", self.f.repo, "rm", "-q", "--cached", RESOLVED], check=True)
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 1)
        self.assertIn(RESOLVED, r.stdout)

    def test_a_studio_pin_in_a_published_copy_is_refused(self):
        self.f.write(RESOLVED, resolved(PROTOCOL, LOG, ("examplekit", "https://example.org/ExampleKit", "r5", "2.0.0")))
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 1)
        self.assertIn("examplekit", r.stdout)

    def test_unreadable_pins_in_a_published_copy_are_refused(self):
        self.f.write(RESOLVED, "{ not json\n")
        r = self.f.run("--published")
        self.assertEqual(r.returncode, 1)
        self.assertIn(RESOLVED, r.stdout)

    def test_a_package_without_the_project_pins_needs_none(self):
        # NetrekServerLib: no Xcode project, so no project pins are expected.
        os.remove(os.path.join(self.f.repo, RESOLVED))
        subprocess.run(["git", "-C", self.f.repo, "rm", "-q", "--cached", RESOLVED], check=True)
        self.f.manifest(BASE_MANIFEST)
        self.assertEqual(self.f.run("--published").returncode, 0)

    def test_published_and_write_do_not_go_together(self):
        r = self.f.run("--published", "--write", os.path.join(self.f.root, "out"))
        self.assertEqual(r.returncode, 2)


class RealManifestTests(unittest.TestCase):
    """The real manifests (SSS-404): the studio's own guides stay private."""

    def load(self, repo):
        sys.path.insert(0, HERE)
        import check_export
        path = os.path.join(repo, "scripts", "export", "manifest.txt")
        if not os.path.isfile(path):
            self.skipTest(f"no {path}")
        with open(path, encoding="utf-8") as f:
            return check_export, check_export.Manifest(f.read())

    def exported(self, repo, paths):
        check_export, manifest = self.load(repo)
        exported, _ = check_export.classify(paths, manifest)
        return exported

    def test_parallax_keeps_its_claude_guide_private(self):
        repo = os.path.dirname(os.path.dirname(HERE))
        self.assertEqual(self.exported(repo, ["CLAUDE.md", "README.md", "NOTICE.md"]), ["README.md", "NOTICE.md"])

    def test_parallax_keeps_old_working_notes_and_the_unlock_plan_private(self):
        # SSS-337: stale refactor notes and the paid unlock's tracking plan are not for the public repo.
        repo = os.path.dirname(os.path.dirname(HERE))
        private = ["docs/IMPLEMENTATION_PLAN.md", "docs/PHASE1_COMPLETE.md", "docs/REFACTOR_SUMMARY.md",
                   "docs/TEST_TARGET_SETUP.md", "docs/UNIT_TEST_PLAN.md", "docs/unlock-funnel.md"]
        self.assertEqual(self.exported(repo, private + ["docs/ARCHITECTURE.md"]), ["docs/ARCHITECTURE.md"])

    def test_paid_app_design_notes_stay_private(self):
        # SSS-337 (2026-11-24): design notes about the paid app and how the studio made it stay private; only the
        # architecture, SwiftLint and server-reasons docs, and the ship and sound sources, go public.
        repo = os.path.dirname(os.path.dirname(HERE))
        private = ["design/ships/prompts.md", "design/design-direction.md", "design/controller-radial-menu.md",
                   "docs/adr/0001-single-player-seam.md", "docs/tvos-controller-mapping-plan.md"]
        public = ["docs/ARCHITECTURE.md", "docs/SWIFTLINT_SETUP.md", "docs/server-reasons.md",
                  "design/ships/README.md", "design/ships/LICENSE.md", "design/ships/trace_ships.py",
                  "design/ships/fed_family.py", "design/sounds/make_sounds.py"]
        self.assertEqual(self.exported(repo, private + public), public)

    def test_the_engine_keeps_its_guide_and_publishing_tools_private(self):
        engine = os.environ.get("NETREKSERVERLIB_DIR") or os.path.join(
            os.path.dirname(os.path.dirname(os.path.dirname(HERE))), "NetrekServerLib")
        self.assertEqual(self.exported(engine, ["CLAUDE.md", "scripts/publish.sh", "scripts/export/manifest.txt",
                                                "README.md", "NOTICE.md", "Package.resolved"]),
                         ["README.md", "NOTICE.md", "Package.resolved"])


if __name__ == "__main__":
    unittest.main(verbosity=1)
