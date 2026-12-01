# Contributing

Thank you for wanting to help. Bug reports, ideas and pull requests are all welcome here.

## How this repository works

This repository is a published copy. The work happens in a private repository, and each release is copied here as
one commit, "Sync from Silent Spice, <date>". So a pull request here is not merged here. Instead:

1. Open an issue or a pull request on this repository.
2. If the change is accepted, it is applied by hand to the private repository, with you credited in that commit
   (a `Co-authored-by:` line with the name and email from your commit, and your `Signed-off-by:` line).
3. It comes back out here with the next sync. The sync commit carries those `Co-authored-by:` and `Signed-off-by:`
   lines, so your credit shows here too. The pull request is then closed with a note that says so.

Small, focused pull requests are the easiest to apply. If you plan something large, open an issue first so we can
talk about it.

## Sign your commits (DCO)

Every commit in a pull request needs a Developer Certificate of Origin sign-off: a line at the end of the commit
message that says you wrote the change, or otherwise have the right to submit it under this project's licence.
Git adds it for you:

```bash
git commit -s
```

That adds a line like `Signed-off-by: Your Name <you@example.com>`. The full text of the certificate is at
https://developercertificate.org/. There is no contributor licence agreement: what comes in under the MIT License
goes out under the MIT License.

Changes to the ship outlines are contributed under CC BY 4.0, as the outlines are.

## Before you open a pull request

- Build with `scripts/bootstrap.sh` and the steps in `README.md`, and run the tests:
  `xcodebuild test -scheme ParallaxCoreTests -destination 'platform=macOS'`.
- Add a test for any change in behaviour.
- A new file must be listed in `scripts/export/manifest.txt`, or the export check fails:
  `python3 -B scripts/export/check_export.py --published`.
- Keep to the classic Netrek protocol and rules. Parallax plays on the same servers as every other client.

## Reporting a security problem

Please don't open a public issue. Use GitHub's private vulnerability reporting on this repository.
