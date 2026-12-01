#!/bin/bash
#
# A stub checkout that sits two folders below a real ParallaxMissions must still build with the
# placeholders (SSS-400). Xcode resolves the include at the end of Config/Shared.xcconfig from the
# project folder too, so without the stub's own Config/Studio.xcconfig it would find the real one.
# Builds two small layouts in a temp folder (parallax from HEAD, with the scripts, Config and project file
# taken from the working tree as they are now) and reads the build settings (no build, no signing):
#   outer/ParallaxMissions            a "real" Studio.xcconfig with fixture values
#   outer/inner/parallax + stub       the nested stub: must show the placeholders
#   flat/parallax + stub whose own Studio.xcconfig has fixture values: must show them
# Usage: scripts/test_nested_stub.sh   (set XCODE_LOCK to serialize xcodebuild with other jobs)

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(dirname "$HERE")
ENGINE=${NETREKSERVERLIB_DIR:-$REPO/../NetrekServerLib}
T=$(mktemp -d "${TMPDIR:-/tmp}/nested-stub.XXXXXX")
trap 'git -C "$REPO" worktree remove --force "$T/outer/inner/parallax" 2>/dev/null; git -C "$REPO" worktree remove --force "$T/flat/parallax" 2>/dev/null; rm -rf "$T"' EXIT
PASS=0; FAIL=0
check() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "FAIL $1: got '$3', want '$2'"; fi; }

run() { if [ -n "${XCODE_LOCK:-}" ]; then lockf "$XCODE_LOCK" "$@"; else "$@"; fi; }

# check_setting <label> <wanted value> <layout folder> <setting>: the ParallaxIPad app target's value, read from
# the layout's own derived-data folder. It fails if xcodebuild fails or the setting is not listed at all;
# a setting that is listed with nothing after it is a real empty value (what "no team" is).
check_setting() {
  local label=$1 want=$2 dir=$3/parallax name=$4 out rc listed
  out=$(cd "$dir" && run xcodebuild -project Parallax.xcodeproj -scheme ParallaxIPad -configuration Release \
        -derivedDataPath "$3/dd" -showBuildSettings 2>"$3/xcodebuild.err")
  rc=$?
  if [ $rc != 0 ]; then FAIL=$((FAIL+1)); echo "FAIL $label: xcodebuild exited $rc: $(head -c 200 "$3/xcodebuild.err")"; return; fi
  # only the app target's block, not the other targets the scheme builds. Xcode leaves a setting with an empty
  # value out of the listing, so "not listed" means empty, but only once the target's block was found.
  listed=$(printf '%s\n' "$out" | awk -v want="$name" '
    /^Build settings for action build and target / { inside = ($0 ~ /target ParallaxIPad:$/); if (inside) block = 1 }
    inside && $1 == want && $2 == "=" { sub(/^[^=]*=[ ]?/, ""); value = $0; found = 1 }
    END { if (block) print "BLOCK:" (found ? value : "") }')
  if [ -z "$listed" ]; then FAIL=$((FAIL+1)); echo "FAIL $label: no build settings for the ParallaxIPad target in the output"; return; fi
  check "$label" "$want" "${listed#BLOCK:}"
}

layout() {  # layout <folder> : parallax worktree with the engine beside it, and a bootstrapped stub
  # (NetrekProtocol comes by URL, SSS-401)
  mkdir -p "$1"
  git -C "$REPO" worktree add --detach "$1/parallax" HEAD >/dev/null 2>&1 || { echo "cannot make a worktree"; exit 1; }
  ln -s "$(cd "$ENGINE" && pwd -P)" "$1/NetrekServerLib"
  # The link must lead to a real package, or the build settings would fail for the wrong reason.
  [ -f "$1/NetrekServerLib/Package.swift" ] || { echo "the NetrekServerLib link leads nowhere ($ENGINE)"; exit 1; }
  # The working tree as it is now, committed or not: the scripts, the xcconfig files and the project file.
  rsync -a "$REPO/scripts/" "$1/parallax/scripts/"
  rsync -a "$REPO/Config/" "$1/parallax/Config/"
  rsync -a "$REPO/Parallax.xcodeproj/" "$1/parallax/Parallax.xcodeproj/"
  rsync -a "$REPO/Packages/" "$1/parallax/Packages/"
  (cd "$1/parallax" && scripts/bootstrap.sh >/dev/null)
}

# The "real" checkout two levels up, with fixture studio values.
mkdir -p "$T/outer/ParallaxMissions/Config"
printf 'PARALLAX_BUNDLE_ID = com.example.outer-real\nPARALLAX_TEAM_ID = TEAMOUTER99\n' > "$T/outer/ParallaxMissions/Config/Studio.xcconfig"
layout "$T/outer/inner"
check_setting "nested stub: placeholder bundle ID" org.example.netrek-client "$T/outer/inner" PRODUCT_BUNDLE_IDENTIFIER
check_setting "nested stub: no team (listed, and empty)" "" "$T/outer/inner" DEVELOPMENT_TEAM

# A checkout whose own ParallaxMissions has studio values gets them.
layout "$T/flat"
mkdir -p "$T/flat/ParallaxMissions/Config"
printf 'PARALLAX_BUNDLE_ID = com.example.flat-real\nPARALLAX_TEAM_ID = TEAMFLAT111\n' > "$T/flat/ParallaxMissions/Config/Studio.xcconfig"
check_setting "own studio file: its bundle ID" com.example.flat-real "$T/flat" PRODUCT_BUNDLE_IDENTIFIER
check_setting "own studio file: its team" TEAMFLAT111 "$T/flat" DEVELOPMENT_TEAM

# A setting that does not exist is a failure, not an empty value.
# A wanted value that is not there fails (the check cannot be satisfied by a setting that does not exist).
check_setting "a missing setting is not a wanted value" "something" "$T/flat" NO_SUCH_SETTING_AT_ALL 2>&1 | grep -q "^FAIL" && PASS=$((PASS+1)) || { FAIL=$((FAIL+1)); echo "FAIL the check accepted a setting that is not there"; }

echo "nested stub tests: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
