# ParallaxMissions (open-source stub)

The missions, Skirmish and tutorial of the App Store build are closed. This
stub stands in for them so a fresh clone builds and plays online.

`scripts/bootstrap.sh` copies this folder to `../ParallaxMissions`. It has the
real package's name, product and `makeSinglePlayerProvider()`, and returns a
provider with nothing in it. The empty file `.parallax-missions-stub` marks it:
the archive guard (in the private repo's `scripts/testflight`) refuses to upload
a build made with it, and the "missions are present" test skips itself when it
sees the file.

It has no `AppTests/` folder: the `ParallaxMissionsAppTests` target takes its
files from `../ParallaxMissions/AppTests` in the private repo (SSS-401), so that
scheme does not build with the stub. `ParallaxCoreTests` and the three apps do.

It carries no studio identity. Its `Config/Studio.xcconfig` is empty on
purpose (SSS-400). Xcode also tries the include at the end of
`Config/Shared.xcconfig` from the project folder, so a stub checkout two
folders below a real ParallaxMissions would otherwise read the real one. With
its own file there, the stub's is found first. So `Config/Shared.xcconfig`
keeps its placeholders: bundle ID `org.example.netrek-client`, no team, no
Game Center, no report address, and entitlements with no studio keys.

It also has neutral placeholder art in `Assets/`, in the same places and names as the
studio's private art (SSS-393): `AppIcon.icon` for iPad and Mac, a `StudioArt.xcassets`
catalog per platform (`iPad`, `Mac`, `TV`) with a plain launch mark, and a "Placeholder
Icon" brand-asset set for Apple TV. There are no achievement badges, because a build with
no missions never shows one. `scripts/make_placeholder_art.py` writes these files.

It supplies no analytics sink, so the app sends no events and shows no switch for
them (SSS-402). It supplies no colours and no wordmark. The open app then uses neutral colour
values and shows its name in plain type on the Play menu (SSS-399).
