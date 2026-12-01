#!/usr/bin/env python3
"""Publish the open tree (SSS-404): copy the export into a checkout of the public repo and commit it there.

    python3 -B scripts/export/publish.py --target <checkout of the public repo>
    python3 -B scripts/export/publish.py --target <checkout> --repo <repo to publish> --public-repo silentspice/X
    python3 -B scripts/export/publish.py --version

It runs the export check first (check_export.py --write, beside this script) on the repo to publish (by default
the repo this script is in; NetrekServerLib passes its own), and stops if the check fails. Then it makes the
checkout's files the exported files exactly: files that left the export are removed, and the rest are copied
over. It makes one commit, "Sync from Silent Spice, <date>", and prints the push command. It never pushes, and it
never copies history: the export has no .git, and the commit is made in the target's own history.

The sync commit carries credit for outside changes: the Co-authored-by and Signed-off-by trailers of the private
commits since the last sync, once each, and a Synced-From trailer naming the private revision it was made from.
The next sync starts from that Synced-From revision. The first sync carries no older trailers unless --since names
a private revision to start from.

The commit's author and committer must be GitHub no-reply addresses (<id>+<login>@users.noreply.github.com),
so no personal email goes public: set user.email in the target checkout first.

It refuses when:
  - the repo to publish has changes that are not committed, or files git is told to ignore changes to
    (assume-unchanged or skip-worktree), so the export would not match a commit;
  - the target is not the top of a git checkout, is on a detached HEAD, has changes or hidden files, its origin is
    not the public repo (--public-repo, default silentspice/parallax, or exactly --expect-origin), or it shares a
    first commit with the repo to publish (a clone of the private repo);
  - the export check fails;
  - an exported file still holds the licence-holder placeholder (see PLACEHOLDER below), in UTF-8 or UTF-16: a
    LICENSE must name its holder before it goes public;
  - the last sync's Synced-From revision is not in the private history (give --since).
Before the copy starts a refusal changes nothing. A failure after it starts (a file that can't be replaced, a
failed commit) puts the target back as it was, then refuses.

Exit codes: 0 published (or nothing to publish), 1 refused, 2 usage error.
"""

import argparse
import datetime
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

PUBLISH_VERSION = 2   # scripts/publish.sh in NetrekServerLib checks this
HERE = os.path.dirname(os.path.abspath(__file__))
CHECK = os.path.join(HERE, "check_export.py")
# Built in two parts so this file does not hold the placeholder itself (it is exported too).
PLACEHOLDER = "LICENCE_HOLDER" + "_TBD"
MESSAGE = "Sync from Silent Spice, {date}"
CREDIT_KEYS = ("Co-authored-by", "Signed-off-by")
SOURCE_KEY = "Synced-From"


class Refused(Exception):
    pass


def git(repo, *args, check=True, stdin=None):
    # Literal pathspecs: a file named with * or : is that file, never a pattern.
    env = dict(os.environ, GIT_LITERAL_PATHSPECS="1")
    result = subprocess.run(["git", "-C", repo, *args], capture_output=True, input=stdin, env=env)
    if check and result.returncode != 0:
        raise Refused(f"git {' '.join(args)} failed in {repo}: {result.stderr.decode('utf-8', 'replace').strip()}")
    return result


def out(repo, *args):
    return git(repo, *args).stdout.decode("utf-8").strip()


def toplevel(path):
    result = git(path, "rev-parse", "--show-toplevel", check=False)
    if result.returncode != 0:
        return None
    return os.path.realpath(result.stdout.decode("utf-8").strip())


def common_dir(path):
    return os.path.realpath(out(path, "rev-parse", "--path-format=absolute", "--git-common-dir"))


def has_head(path):
    return git(path, "rev-parse", "-q", "--verify", "HEAD", check=False).returncode == 0


def status_lines(path):
    text = git(path, "status", "--porcelain", "--untracked-files=all").stdout.decode("utf-8")
    return [line for line in text.splitlines() if line.strip()]


def hidden_files(path):
    """Files git is told not to look at: assume-unchanged (a lower-case tag) or skip-worktree (S)."""
    text = git(path, "ls-files", "-v", "-z").stdout.decode("utf-8")
    return [entry[2:] for entry in text.split("\0") if entry and (entry[0].islower() or entry[0] == "S")]


def check_clean(path, what):
    dirty = status_lines(path)
    if dirty:
        raise Refused(f"{path} has changes or files that are not committed; {what}:\n  " + "\n  ".join(dirty[:10]))
    hidden = hidden_files(path)
    if hidden:
        raise Refused(f"{path} has files marked assume-unchanged or skip-worktree, so changes to them would not "
                      "show; clear the marks (git update-index --no-assume-unchanged / --no-skip-worktree):\n  "
                      + "\n  ".join(hidden[:10]))


def check_repo(repo):
    if toplevel(repo) != os.path.realpath(repo):
        raise Refused(f"{repo} is not the top of a git checkout")
    check_clean(repo, "commit or stash them first")


def github_name(url):
    """owner/name from a GitHub remote URL (https, ssh or scp form), lower case; None for any other URL."""
    m = re.match(r"^(?:https://|ssh://git@|git@)github\.com[:/]+([^/]+)/([^/]+?)(?:\.git)?/?$", url.strip())
    return f"{m.group(1)}/{m.group(2)}".lower() if m else None


def check_target(target, repo, public_repo, expect_origin):
    if not os.path.isdir(target) or toplevel(target) != os.path.realpath(target):
        raise Refused(f"{target} is not the top of a git checkout; clone the public repo there first")
    if common_dir(target) == common_dir(repo):
        raise Refused(f"{target} is a checkout of the repo being published; give a checkout of the public repo")
    origin = git(target, "remote", "get-url", "origin", check=False)
    url = origin.stdout.decode("utf-8").strip() if origin.returncode == 0 else ""
    if expect_origin is not None:
        if url != expect_origin:
            raise Refused(f"{target}'s origin is {url or 'not set'}, not {expect_origin}")
    elif github_name(url) != public_repo.lower():
        raise Refused(f"{target}'s origin is {url or 'not set'}, not github.com/{public_repo}; give a clone of "
                      "the public repo (or name another with --public-repo)")
    if git(target, "symbolic-ref", "-q", "HEAD", check=False).returncode != 0:
        raise Refused(f"{target} is on a detached HEAD; check out its branch first")
    check_clean(target, "nothing was changed")
    if has_head(target):
        shared = set(out(target, "rev-list", "--max-parents=0", "HEAD").split()) & \
            set(out(repo, "rev-list", "--max-parents=0", "HEAD").split())
        if shared:
            raise Refused(f"{target} shares a first commit with {repo}: it is a clone of the private repo, "
                          "not of the public one")


NOREPLY_SUFFIX = "@users.noreply.github.com"


def check_public_email(target):
    """The public commit must show a GitHub no-reply address, never a personal email (leak check, 2026-11-24).
    `git var` gives the identity the commit will really use: GIT_AUTHOR_*/GIT_COMMITTER_* first, then config."""
    for role in ("AUTHOR", "COMMITTER"):
        ident = out(target, "var", f"GIT_{role}_IDENT")
        email = ident[ident.find("<") + 1:ident.find(">")] if "<" in ident else ""
        if not email.lower().endswith(NOREPLY_SUFFIX):
            raise Refused(f"the {role.lower()} email for {target} is {email or 'not set'}, not a GitHub no-reply "
                          f"address; set one first, for example: git -C {shlex.quote(target)} config user.email "
                          f"<id>+<login>{NOREPLY_SUFFIX} (and unset GIT_{role}_EMAIL)")


def exported_files(root):
    files = []
    for folder, dirs, names in os.walk(root):
        dirs.sort()
        for name in sorted(names):
            files.append(os.path.relpath(os.path.join(folder, name), root))
    return files


def run_check(repo, export):
    result = subprocess.run([sys.executable, "-B", CHECK, "--repo", repo, "--write", export],
                            capture_output=True, text=True)
    if result.returncode != 0:
        raise Refused("the export check failed; nothing was published:\n" + (result.stdout + result.stderr).strip())
    return result.stdout.strip()


def find_placeholder(root, files):
    tokens = [PLACEHOLDER.encode(e) for e in ("utf-8", "utf-16-le", "utf-16-be")]
    found = []
    for path in files:
        with open(os.path.join(root, path), "rb") as f:
            data = f.read()
        if any(t in data for t in tokens):
            found.append(path)
    return found


def credits(repo, target, since):
    """The credit trailers to carry, and a note on where they start."""
    start = since
    if start is None and has_head(target):
        start = git(target, "log", "-1", f"--format=%(trailers:key={SOURCE_KEY},valueonly)").stdout \
            .decode("utf-8").strip() or None
        if start is None:
            return [], "the target's last commit has no Synced-From trailer, so no credit trailers are carried"
    if start is None:
        return [], "first sync: no older credit trailers are carried (give --since to start from a revision)"
    if git(repo, "merge-base", "--is-ancestor", start, "HEAD", check=False).returncode != 0:
        raise Refused(f"the last sync's source {start} is not in {repo}'s history (rewritten?); "
                      "give --since <revision> to say where the new work starts")
    keys = ",".join(f"key={k}" for k in CREDIT_KEYS)
    text = out(repo, "log", "--reverse", f"--format=%(trailers:{keys},unfold)", f"{start}..HEAD")
    seen, lines = set(), []
    for line in text.splitlines():
        key, sep, value = line.partition(":")
        if not sep:
            continue
        name = next((k for k in CREDIT_KEYS if k.lower() == key.strip().lower()), None)
        if name and (name, value.strip().lower()) not in seen:
            seen.add((name, value.strip().lower()))
            lines.append(f"{name}: {value.strip()}")
    return lines, f"credit trailers from {start[:12]}.. ({len(lines)})"


def sync(export, files, target):
    """Make the target's tracked files exactly the exported files."""
    exported = set(files)
    tracked = [p for p in git(target, "ls-files", "-z").stdout.decode("utf-8").split("\0") if p]
    stale = [p for p in tracked if p not in exported]
    if stale:
        git(target, "rm", "-q", "--cached", "--", *stale)
        for path in stale:
            full = os.path.join(target, path)
            if os.path.lexists(full):
                os.remove(full)
            prune_empty(os.path.dirname(full), target)
    for path in files:
        dest = os.path.join(target, path)
        if os.path.isdir(dest) and not os.path.islink(dest):
            shutil.rmtree(dest)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        if os.path.lexists(dest):
            os.remove(dest)
        shutil.copy2(os.path.join(export, path), dest)
    # -f: a file the export carries is added even when the public .gitignore would skip it.
    with tempfile.NamedTemporaryFile("wb", delete=False) as listing:
        listing.write(b"\0".join(p.encode("utf-8") for p in files))
    try:
        git(target, "add", "-f", "--pathspec-from-file", listing.name, "--pathspec-file-nul")
    finally:
        os.remove(listing.name)


def restore(target, files, born):
    """Put the target back as it was before the copy: the last commit's files, nothing else."""
    if born:
        git(target, "reset", "-q", "--hard", check=False)
    else:
        git(target, "read-tree", "--empty", check=False)
    tracked = set(p for p in git(target, "ls-files", "-z", check=False).stdout.decode("utf-8").split("\0") if p)
    for path in files:
        full = os.path.join(target, path)
        if path not in tracked and (os.path.isfile(full) or os.path.islink(full)):
            os.remove(full)
            prune_empty(os.path.dirname(full), target)
    git(target, "clean", "-fdq", check=False)


def prune_empty(folder, top):
    top = os.path.realpath(top)
    while os.path.realpath(folder) != top and os.path.isdir(folder) and not os.listdir(folder):
        os.rmdir(folder)
        folder = os.path.dirname(folder)


def publish(repo, target, date, public_repo, expect_origin, since):
    check_repo(repo)
    check_target(target, repo, public_repo, expect_origin)
    check_public_email(target)
    source = out(repo, "rev-parse", "HEAD")
    trailers, note = credits(repo, target, since)
    born = has_head(target)
    with tempfile.TemporaryDirectory() as tmp:
        export = os.path.join(tmp, "export")
        summary = run_check(repo, export)
        files = exported_files(export)
        if any(p == ".git" or p.startswith(".git/") for p in files):
            raise Refused("the export holds a .git path; history must never be copied")
        held = find_placeholder(export, files)
        if held:
            raise Refused(f"{len(held)} exported file(s) still hold the licence-holder placeholder {PLACEHOLDER}; "
                          "put in the holder's name first:\n  " + "\n  ".join(held))
        print(summary)
        try:
            sync(export, files, target)
            changes = out(target, "status", "--porcelain").splitlines()
            if not changes:
                print(f"Nothing to publish: {target} already matches the export ({len(files)} files).")
                return 0
            message = MESSAGE.format(date=date) + "\n\n" + "\n".join(trailers + [f"{SOURCE_KEY}: {source}"]) + "\n"
            git(target, "commit", "-q", "-F", "-", stdin=message.encode("utf-8"))
        except (Refused, OSError) as e:
            restore(target, files, born)
            raise Refused(f"{e}\nThe target was put back as it was.") from e
    added = sum(1 for c in changes if c.startswith("A"))
    removed = sum(1 for c in changes if c.startswith("D"))
    commit = out(target, "rev-parse", "--short", "HEAD")
    branch = out(target, "symbolic-ref", "--short", "HEAD")
    print(f"Committed {commit} \"{MESSAGE.format(date=date)}\" in {target}: {len(files)} files "
          f"({added} added, {len(changes) - added - removed} changed, {removed} removed); {note}.")
    print("Not pushed. Look it over, then push it yourself:")
    print(f"  git -C {shlex.quote(target)} push origin {shlex.quote(branch)}")
    return 0


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--version", action="store_true", help="print this script's version and stop")
    parser.add_argument("--target", help="a clean checkout of the public repo")
    parser.add_argument("--repo", default=os.path.dirname(os.path.dirname(HERE)),
                        help="the repo to publish (default: the one this script is in)")
    parser.add_argument("--public-repo", default="silentspice/parallax",
                        help="the GitHub owner/name the target's origin must be (default silentspice/parallax)")
    parser.add_argument("--expect-origin", help="instead, the exact origin URL the target must have")
    parser.add_argument("--since", help="the private revision the new work starts after, for the credit trailers")
    parser.add_argument("--date", default=datetime.date.today().isoformat(), help="the date in the commit message")
    args = parser.parse_args(argv)
    if args.version:
        print(f"publish.py {PUBLISH_VERSION}")
        return 0
    if not args.target:
        print("--target is required")
        return 2
    try:
        datetime.date.fromisoformat(args.date)
    except ValueError:
        print(f"--date must be YYYY-MM-DD, not {args.date}")
        return 2
    try:
        return publish(os.path.abspath(args.repo), os.path.abspath(args.target), args.date, args.public_repo,
                       args.expect_origin, args.since)
    except Refused as e:
        print(f"REFUSED: {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
