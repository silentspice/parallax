#!/usr/bin/env python3
"""Tests for publish.py (SSS-404), on small git repos and a bare "public" repo made in a temp folder.

Run: python3 -B scripts/export/test_publish.py
"""

import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "publish.py")
PLACEHOLDER = "LICENCE_HOLDER" + "_TBD"

MANIFEST = """\
export scripts/export/manifest.txt
export Shared/**
export LICENSE
keep Private/**
"""

PUBLIC_URL = "https://github.com/silentspice/parallax.git"

NOREPLY = "1+test@users.noreply.github.com"
ENV = {"GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": NOREPLY,
       "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": NOREPLY}


def git(repo, *args):
    env = dict(os.environ, **ENV)
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True, check=True, env=env).stdout


class Fixture:
    """A private repo with a manifest, ParallaxMissions beside it, a bare public repo and a clone of it."""

    def __init__(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = self.tmp.name
        self.repo = os.path.join(root, "parallax")
        self.missions = os.path.join(root, "ParallaxMissions")
        self.bare = os.path.join(root, "public.git")
        self.target = os.path.join(root, "public")
        os.makedirs(os.path.join(self.missions, "export"))
        with open(os.path.join(self.missions, "export", "closed-terms.txt"), "w") as f:
            f.write("text QA8F-TEAM\n")
        subprocess.run(["git", "init", "-q", "-b", "main", self.repo], check=True)
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", self.bare], check=True)
        subprocess.run(["git", "clone", "-q", self.bare, self.target], check=True, capture_output=True)
        # The target's origin names the public repo, as a real clone of it does; nothing is ever pushed.
        git(self.target, "remote", "set-url", "origin", PUBLIC_URL)
        self.write("scripts/export/manifest.txt", MANIFEST)
        self.write("Shared/A.swift", "let a = 1\n")
        self.write("Shared/B.swift", "let b = 2\n")
        self.write("LICENSE", "MIT License\n\nCopyright (c) 2026 Example Holder\n")
        self.write("Private/notes.md", "QA8F-TEAM is ours\n")
        self.commit("private one")
        self.commit("private two", allow_empty=True)

    def write(self, path, body, repo=None):
        full = os.path.join(repo or self.repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as f:
            f.write(body)

    def remove(self, path):
        git(self.repo, "rm", "-q", path)

    def commit(self, message, allow_empty=False):
        """`message` may carry trailers after a blank line."""
        git(self.repo, "add", "-A")
        git(self.repo, "commit", "-q", "-m", message, *(["--allow-empty"] if allow_empty else []))

    def run(self, *args, target=None, env=None):
        """`env` overrides ENV; a None value removes that variable."""
        full = dict(os.environ, **ENV)
        for key, value in (env or {}).items():
            if value is None:
                full.pop(key, None)
            else:
                full[key] = value
        env = full
        env.pop("PARALLAXMISSIONS_DIR", None)
        return subprocess.run([sys.executable, "-B", SCRIPT, "--repo", self.repo, "--target", target or self.target,
                               "--date", "2026-12-01", *args], capture_output=True, text=True, env=env)

    def log(self):
        return git(self.target, "log", "--format=%s").splitlines() if self.has_commits() else []

    def message(self):
        return git(self.target, "log", "-1", "--format=%B").strip()

    def status(self):
        return git(self.target, "status", "--porcelain", "--untracked-files=all", "--ignored")

    def has_commits(self):
        return subprocess.run(["git", "-C", self.target, "rev-parse", "-q", "--verify", "HEAD"],
                              capture_output=True).returncode == 0

    def target_files(self):
        return sorted(p for p in git(self.target, "ls-files").splitlines() if p)

    def bare_refs(self):
        return git(self.bare, "for-each-ref", "--format=%(refname)").split()


class PublishTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)

    def test_the_first_publish_is_one_commit_of_the_exported_files(self):
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.f.log(), ["Sync from Silent Spice, 2026-12-01"])
        self.assertEqual(self.f.target_files(),
                         ["LICENSE", "Shared/A.swift", "Shared/B.swift", "scripts/export/manifest.txt"])
        self.assertFalse(os.path.exists(os.path.join(self.f.target, "Private")))

    def test_it_never_pushes_and_prints_the_push_command(self):
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertEqual(self.f.bare_refs(), [], "the public repo must not receive anything")
        self.assertIn(f"git -C {self.f.target} push origin main", r.stdout)
        self.assertIn("Not pushed", r.stdout)

    def test_history_is_never_copied(self):
        self.f.run()
        self.assertNotIn("private one", git(self.f.target, "log", "--all", "--format=%s"))
        self.assertEqual(len(git(self.f.target, "rev-list", "--all").split()), 1)

    def test_files_that_left_the_export_are_removed(self):
        self.f.run()
        self.f.remove("Shared/B.swift")
        self.f.write("Shared/Deep/C.swift", "let c = 3\n")
        self.f.commit("move")
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertEqual(self.f.target_files(),
                         ["LICENSE", "Shared/A.swift", "Shared/Deep/C.swift", "scripts/export/manifest.txt"])
        self.assertFalse(os.path.exists(os.path.join(self.f.target, "Shared", "B.swift")))
        self.assertEqual(len(self.f.log()), 2)

    def test_a_file_moved_to_keep_leaves_the_public_repo(self):
        self.f.run()
        self.f.write("scripts/export/manifest.txt", MANIFEST.replace("export LICENSE", "keep LICENSE"))
        self.f.commit("keep the licence")
        self.assertEqual(self.f.run().returncode, 0)
        self.assertNotIn("LICENSE", self.f.target_files())

    def test_nothing_changed_makes_no_commit(self):
        self.f.run()
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("Nothing to publish", r.stdout)
        self.assertEqual(len(self.f.log()), 1)

    def test_a_changed_file_is_published(self):
        self.f.run()
        self.f.write("Shared/A.swift", "let a = 10\n")
        self.f.commit("change")
        self.f.run()
        with open(os.path.join(self.f.target, "Shared", "A.swift")) as fh:
            self.assertEqual(fh.read(), "let a = 10\n")

    def test_a_failed_export_check_publishes_nothing(self):
        self.f.write("Shared/Leak.swift", "let team = \"QA8F-TEAM\"\n")
        self.f.commit("leak")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("export check failed", r.stdout)
        self.assertEqual(self.f.log(), [])
        self.assertEqual(os.listdir(self.f.target), [".git"])

    def test_the_licence_holder_placeholder_blocks_publishing(self):
        self.f.write("LICENSE", f"MIT License\n\nCopyright (c) 2026 {PLACEHOLDER}\n")
        self.f.commit("placeholder")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn(PLACEHOLDER, r.stdout)
        self.assertIn("LICENSE", r.stdout)
        self.assertEqual(self.f.log(), [])
        self.assertEqual(os.listdir(self.f.target), [".git"])

    def test_the_placeholder_is_found_in_any_exported_file(self):
        self.f.write("Shared/Credits.swift", f"let holder = \"{PLACEHOLDER}\"\n")
        self.f.commit("placeholder in code")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("Shared/Credits.swift", r.stdout)

    def test_the_placeholder_in_a_kept_file_does_not_block(self):
        self.f.write("Private/LICENSE-draft", f"Copyright (c) 2026 {PLACEHOLDER}\n")
        self.f.commit("draft")
        self.assertEqual(self.f.run().returncode, 0)

    def test_this_script_does_not_hold_the_placeholder_itself(self):
        # Both scripts are exported, so neither may spell the token out whole.
        for name in ("publish.py", "test_publish.py"):
            with open(os.path.join(HERE, name)) as fh:
                self.assertNotIn(PLACEHOLDER, fh.read(), name)

    def test_a_dirty_target_is_refused(self):
        self.f.run()
        self.f.write("Shared/A.swift", "edited in the public checkout\n", repo=self.f.target)
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not committed", r.stdout)
        self.assertEqual(len(self.f.log()), 1)

    def test_an_untracked_file_in_the_target_is_refused(self):
        self.f.write("stray.txt", "hello\n", repo=self.f.target)
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("stray.txt", r.stdout)

    def test_uncommitted_changes_in_the_private_repo_are_refused(self):
        self.f.write("Shared/A.swift", "not committed\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not committed", r.stdout)
        self.assertEqual(self.f.log(), [])

    def test_a_target_that_is_not_a_checkout_is_refused(self):
        plain = os.path.join(self.f.tmp.name, "plain")
        os.makedirs(plain)
        r = self.f.run(target=plain)
        self.assertEqual(r.returncode, 1)
        self.assertIn("not the top of a git checkout", r.stdout)

    def test_a_subfolder_of_a_checkout_is_refused(self):
        sub = os.path.join(self.f.target, "sub")
        os.makedirs(sub)
        self.assertEqual(self.f.run(target=sub).returncode, 1)

    def test_the_private_repo_is_never_the_target(self):
        r = self.f.run(target=self.f.repo)
        self.assertEqual(r.returncode, 1)
        self.assertIn("repo being published", r.stdout)

    def test_a_worktree_of_the_private_repo_is_never_the_target(self):
        tree = os.path.join(self.f.tmp.name, "tree")
        git(self.f.repo, "worktree", "add", "-q", "-b", "other", tree)
        r = self.f.run(target=tree)
        self.assertEqual(r.returncode, 1)
        self.assertIn("repo being published", r.stdout)

    def test_a_bad_date_is_a_usage_error(self):
        r = self.f.run("--date", "12-01")
        self.assertEqual(r.returncode, 2)

    def test_an_executable_script_stays_executable(self):
        self.f.write("Shared/run.sh", "#!/bin/sh\necho hi\n")
        os.chmod(os.path.join(self.f.repo, "Shared", "run.sh"), 0o755)
        self.f.commit("script")
        self.f.run()
        mode = git(self.f.target, "ls-files", "-s", "Shared/run.sh").split()[0]
        self.assertEqual(mode, "100755")

    def test_a_file_the_public_gitignore_skips_is_still_published(self):
        self.f.write(".gitignore", "*.log\n")
        self.f.write("Shared/keep.log", "tracked on purpose\n")
        git(self.f.repo, "add", "-f", "Shared/keep.log")
        self.f.write("scripts/export/manifest.txt", MANIFEST + "export .gitignore\n")
        self.f.commit("ignored but tracked")
        self.assertEqual(self.f.run().returncode, 0)
        self.assertIn("Shared/keep.log", self.f.target_files())


class TargetIdentityTests(unittest.TestCase):
    """The target must be a checkout of the public repo, never of the private one (SSS-404 review)."""

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)

    def test_a_target_whose_origin_is_not_the_public_repo_is_refused(self):
        git(self.f.target, "remote", "set-url", "origin", "https://github.com/someone/parallax.git")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("silentspice/parallax", r.stdout)
        self.assertEqual(self.f.log(), [])

    def test_a_target_with_no_origin_is_refused(self):
        git(self.f.target, "remote", "remove", "origin")
        self.assertEqual(self.f.run().returncode, 1)

    def test_the_ssh_form_of_the_public_url_is_accepted(self):
        git(self.f.target, "remote", "set-url", "origin", "git@github.com:silentspice/parallax.git")
        self.assertEqual(self.f.run().returncode, 0)

    def test_another_public_repo_is_named_with_a_flag(self):
        git(self.f.target, "remote", "set-url", "origin", "https://github.com/silentspice/NetrekServerLib")
        self.assertEqual(self.f.run().returncode, 1)
        self.assertEqual(self.f.run("--public-repo", "silentspice/NetrekServerLib").returncode, 0)

    def test_an_exact_origin_can_be_expected_instead(self):
        git(self.f.target, "remote", "set-url", "origin", self.f.bare)
        self.assertEqual(self.f.run("--expect-origin", self.f.bare).returncode, 0)

    def test_a_clone_of_the_private_repo_is_refused_even_with_the_public_origin(self):
        clone = os.path.join(self.f.tmp.name, "private-clone")
        subprocess.run(["git", "clone", "-q", self.f.repo, clone], check=True)
        git(clone, "remote", "set-url", "origin", PUBLIC_URL)
        r = self.f.run(target=clone)
        self.assertEqual(r.returncode, 1)
        self.assertIn("first commit", r.stdout)

    def test_a_detached_target_is_refused(self):
        self.f.run()
        git(self.f.target, "checkout", "-q", "--detach")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("detached", r.stdout)

    def test_the_push_command_quotes_the_path(self):
        spaced = os.path.join(self.f.tmp.name, "public copy")
        subprocess.run(["git", "clone", "-q", self.f.bare, spaced], check=True, capture_output=True)
        git(spaced, "remote", "set-url", "origin", PUBLIC_URL)
        r = self.f.run(target=spaced)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn(f"git -C '{spaced}' push origin main", r.stdout)


class PublicEmailTests(unittest.TestCase):
    """The public commit shows a GitHub no-reply address, never a personal one (leak check, 2026-11-24)."""

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)

    def test_a_no_reply_author_and_committer_are_published(self):
        self.assertEqual(self.f.run().returncode, 0)
        self.assertEqual(git(self.f.target, "log", "-1", "--format=%ae %ce").split(), [NOREPLY, NOREPLY])

    def test_a_personal_author_email_is_refused(self):
        r = self.f.run(env={"GIT_AUTHOR_EMAIL": "someone@gmail.com"})
        self.assertEqual(r.returncode, 1)
        self.assertIn("users.noreply.github.com", r.stdout)
        self.assertEqual(self.f.log(), [])

    def test_a_personal_committer_email_is_refused(self):
        r = self.f.run(env={"GIT_COMMITTER_EMAIL": "someone@icloud.com"})
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.f.log(), [])

    def test_the_target_config_email_counts_when_no_override_is_set(self):
        git(self.f.target, "config", "user.email", "someone@gmail.com")
        r = self.f.run(env={"GIT_AUTHOR_EMAIL": None, "GIT_COMMITTER_EMAIL": None})
        self.assertEqual(r.returncode, 1)
        self.assertIn("git -C", r.stdout)
        self.assertEqual(self.f.log(), [])


class HiddenChangesTests(unittest.TestCase):
    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)

    def test_an_assume_unchanged_file_in_the_private_repo_is_refused(self):
        git(self.f.repo, "update-index", "--assume-unchanged", "Shared/A.swift")
        self.f.write("Shared/A.swift", "hidden edit\n")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("Shared/A.swift", r.stdout)

    def test_a_skip_worktree_file_in_the_private_repo_is_refused(self):
        git(self.f.repo, "update-index", "--skip-worktree", "Shared/B.swift")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("Shared/B.swift", r.stdout)

    def test_a_hidden_file_in_the_target_is_refused(self):
        self.f.run()
        git(self.f.target, "update-index", "--assume-unchanged", "LICENSE")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("LICENSE", r.stdout)


class FailureRestoresTests(unittest.TestCase):
    """A failure after the copy starts puts the target back as it was."""

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)

    def failing_hook(self):
        hook = os.path.join(self.f.target, ".git", "hooks", "pre-commit")
        with open(hook, "w") as fh:
            fh.write("#!/bin/sh\nexit 1\n")
        os.chmod(hook, 0o755)

    def test_a_failed_first_commit_leaves_the_target_empty(self):
        self.failing_hook()
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(sorted(os.listdir(self.f.target)), [".git"])
        self.assertEqual(self.f.status(), "")

    def test_a_failed_later_commit_puts_the_last_sync_back(self):
        self.f.run()
        self.f.write("Shared/A.swift", "let a = 2\n")
        self.f.remove("Shared/B.swift")
        self.f.write("Shared/New.swift", "let n = 1\n")
        self.f.commit("change")
        self.failing_hook()
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.f.status(), "")
        self.assertEqual(self.f.target_files(),
                         ["LICENSE", "Shared/A.swift", "Shared/B.swift", "scripts/export/manifest.txt"])
        with open(os.path.join(self.f.target, "Shared", "A.swift")) as fh:
            self.assertEqual(fh.read(), "let a = 1\n")

    def test_a_stale_gitlink_is_refused_and_restored(self):
        self.f.run()
        head = git(self.f.target, "rev-parse", "HEAD").strip()
        git(self.f.target, "update-index", "--add", "--cacheinfo", f"160000,{head},sub")
        os.makedirs(os.path.join(self.f.target, "sub"))
        git(self.f.target, "commit", "-q", "-m", "a gitlink")
        r = self.f.run()
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("sub", r.stdout)
        self.assertEqual(len(self.f.log()), 2)
        self.assertIn("sub", self.f.target_files())


class PathspecTests(unittest.TestCase):
    def test_names_with_glob_characters_are_taken_literally(self):
        f = Fixture()
        self.addCleanup(f.tmp.cleanup)
        f.write("Shared/A*.swift", "let star = 1\n")
        f.write("Shared/AB.swift", "let ab = 1\n")
        f.commit("glob names")
        f.run()
        git(f.repo, "--literal-pathspecs", "rm", "-q", "Shared/A*.swift")
        f.commit("drop the star")
        r = f.run()
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("Shared/AB.swift", f.target_files())
        self.assertNotIn("Shared/A*.swift", f.target_files())


class PlaceholderEncodingTests(unittest.TestCase):
    def test_the_placeholder_in_utf16_is_found(self):
        for encoding in ("utf-16-le", "utf-16-be", "utf-16"):
            f = Fixture()
            self.addCleanup(f.tmp.cleanup)
            path = os.path.join(f.repo, "Shared", "Notice.strings")
            with open(path, "wb") as fh:
                fh.write(f"\"holder\" = \"{PLACEHOLDER}\";".encode(encoding))
            f.commit("utf-16")
            r = f.run()
            self.assertEqual(r.returncode, 1, encoding)
            self.assertIn("Shared/Notice.strings", r.stdout)


class TrailerTests(unittest.TestCase):
    """Credit for outside changes: the sync commit carries the Co-authored-by and Signed-off-by trailers of the
    private commits since the last sync, and records the private revision it was made from."""

    def setUp(self):
        self.f = Fixture()
        self.addCleanup(self.f.tmp.cleanup)

    def head(self):
        return git(self.f.repo, "rev-parse", "HEAD").strip()

    def test_the_first_sync_records_its_source_and_carries_no_old_trailers(self):
        self.f.write("Shared/A.swift", "let a = 3\n")
        self.f.commit("old work\n\nCo-authored-by: Old Hand <old@example.org>")
        self.f.run()
        message = self.f.message()
        self.assertTrue(message.startswith("Sync from Silent Spice, 2026-12-01\n\n"))
        self.assertIn(f"Synced-From: {self.head()}", message)
        self.assertNotIn("Old Hand", message)

    def test_a_later_sync_carries_the_new_commits_trailers_once_each(self):
        self.f.run()
        self.f.write("Shared/A.swift", "let a = 4\n")
        self.f.commit("fix from outside\n\nCo-authored-by: Ann Example <ann@example.org>\n"
                      "Signed-off-by: Ann Example <ann@example.org>")
        self.f.write("Shared/B.swift", "let b = 5\n")
        self.f.commit("another\n\nco-authored-by: Ann Example <ann@example.org>\nCo-authored-by: Bo <bo@example.org>")
        r = self.f.run()
        self.assertEqual(r.returncode, 0, r.stdout)
        message = self.f.message()
        self.assertEqual(message.count("Ann Example <ann@example.org>"), 2)   # one Co-authored-by, one Signed-off-by
        self.assertIn("Co-authored-by: Ann Example <ann@example.org>", message)
        self.assertIn("Signed-off-by: Ann Example <ann@example.org>", message)
        self.assertIn("Co-authored-by: Bo <bo@example.org>", message)
        self.assertIn(f"Synced-From: {self.head()}", message)

    def test_trailers_from_before_the_last_sync_are_not_carried_again(self):
        self.f.write("Shared/A.swift", "let a = 6\n")
        self.f.commit("first\n\nCo-authored-by: Ann Example <ann@example.org>")
        self.f.run("--since", git(self.f.repo, "rev-list", "--max-parents=0", "HEAD").strip())
        self.assertIn("Ann Example", self.f.message())
        self.f.write("Shared/B.swift", "let b = 7\n")
        self.f.commit("second, no trailers")
        self.f.run()
        self.assertNotIn("Ann Example", self.f.message())

    def test_a_last_sync_the_private_history_does_not_hold_is_refused(self):
        self.f.run()
        git(self.f.repo, "commit", "-q", "--amend", "--allow-empty", "-m", "rewritten")
        self.f.write("Shared/A.swift", "let a = 8\n")
        self.f.commit("after the rewrite")
        r = self.f.run()
        self.assertEqual(r.returncode, 1)
        self.assertIn("--since", r.stdout)


if __name__ == "__main__":
    unittest.main()
