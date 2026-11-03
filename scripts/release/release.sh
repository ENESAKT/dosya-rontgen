#!/usr/bin/env bash
#
# One command from a clean working tree to TestFlight (iOS) and/or the Play
# internal testing track (Android) for DosyaRöntgen:
#   assertions -> version bump -> build -> upload -> read-back verification
#
# Deliberately not fastlane. Success is judged by read-backs from the store
# APIs (asc.py wait, play.py verify) and by inspecting the artifact -- never by
# the exit code of a build or upload tool, which lies in both directions on
# this stack (altool under Xcode 26; `flutter build` exiting 1 on a harmless
# warning while writing a good artifact).
#
# D-54: every upload needs the owner's "evet" to "teste gonderelim mi?" first,
# recorded with scripts/release/approve.py as docs/approvals/9a-<build>.json BEFORE this runs.
#
# Usage:
#   scripts/release/release.sh --platform ios|android|both [--notes "..."]
#                              [--track internal] [--dry-run] [--skip-build]
#                              [--no-store] [--repo DIR]
#
#   --dry-run    run every assertion, print the commands, build/upload/write nothing
#   --skip-build reuse the .ipa / .aab already in mobile/build (still bumps nothing
#                new: pass the version it was built with via --reuse-version)
#   --no-store   skip App Store Connect / Play lookups for the build number (offline)
#   --repo DIR   repo root (default: the folder two levels above this script)
#
# Only the internal track is allowed. Production is a separate, owner-gated
# step (ALLOW_PRODUCTION=1 in play.py) and never goes through this script.
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." 2>/dev/null && pwd || true)"

PLATFORM=""
TRACK="internal"
NOTES=""
DRY_RUN=0
SKIP_BUILD=0
REUSE_VERSION=0
NO_STORE=0

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

usage() { sed -n '3,28p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --platform)      PLATFORM="${2:-}"; shift 2 ;;
    --track)         TRACK="${2:-}"; shift 2 ;;
    --notes)         NOTES="${2:-}"; shift 2 ;;
    --repo)          REPO="$(cd "${2:-}" && pwd)"; shift 2 ;;
    --dry-run)       DRY_RUN=1; shift ;;
    --skip-build)    SKIP_BUILD=1; shift ;;
    --reuse-version) REUSE_VERSION=1; shift ;;
    --no-store)      NO_STORE=1; shift ;;
    -h|--help)       usage ;;
    *) die "unknown argument: $1" ;;
  esac
done

case "$PLATFORM" in ios|android|both) ;; *) die "--platform ios|android|both is required" ;; esac
[[ "$TRACK" == "internal" ]] || die "only --track internal is allowed here (got '$TRACK'); production is an owner-gated manual step"
[[ -n "$REPO" && -d "$REPO" ]] || die "repo root '$REPO' is not a Flutter app root; pass --repo"

MOBILE="$REPO"
PUBSPEC_REL="pubspec.yaml"
RELEASES_REL="docs/RELEASES.md"

PY="${RELEASE_PYTHON:-$HOME/.venvs/dosya-rontgen-release/bin/python}"
# No defaults on purpose: the App Store Connect key id and issuer are per owner/team. Put them in the shell
# profile or pass them inline (see README). Android needs UPLOAD_SHA1 (the upload key fingerprint, from Play Console
# -> App signing, or `keytool -list -v -keystore <jks>`).
export ASC_KEY_ID="${ASC_KEY_ID:-}"
export ASC_ISSUER_ID="${ASC_ISSUER_ID:-}"
export IOS_BUNDLE_ID="${IOS_BUNDLE_ID:-com.enesakt.dosyaRontgen}"
export ANDROID_PACKAGE="${ANDROID_PACKAGE:-com.enesakt.dosya_rontgen}"
export PLAY_SERVICE_ACCOUNT_JSON="${PLAY_SERVICE_ACCOUNT_JSON:-$HOME/.config/dosya-rontgen/play-publisher.json}"
unset ALLOW_PRODUCTION   # this script never touches production
IOS_GROUPS="${IOS_GROUPS:-}"          # optional comma list for asc.py distribute; empty = skip
KEYTOOL="${KEYTOOL:-/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool}"
UPLOAD_SHA1="${UPLOAD_SHA1:-}"   # AA:BB:... SHA-1 of THIS app's upload key (required for --platform android|both)
# SHA-1 of the Android debug keystore of the standard Android SDK; an AAB signed with it is always wrong.
DEBUG_SHA1="${DEBUG_SHA1:-1D:45:15:92:1B:6C:6E:60:4D:F2:95:A7:C1:CD:12:AF:C9:19:CD:E4}"

want_ios()     { [[ "$PLATFORM" == ios || "$PLATFORM" == both ]]; }
want_android() { [[ "$PLATFORM" == android || "$PLATFORM" == both ]]; }

# In a dry run a failed assertion is recorded and the run continues, so one
# dry run lists every problem. In a real run it stops immediately.
FAILS=0
fail() {
  if (( DRY_RUN )); then warn "ASSERT FAILED: $*"; FAILS=$((FAILS + 1)); else die "$*"; fi
}

# Print the command in a dry run, execute it otherwise (for commands whose
# exit code is the answer). Build/upload tools do not use this.
show() { printf '    $ %s\n' "$*"; }

log "release $PLATFORM -> $TRACK  (repo: $REPO)$( (( DRY_RUN )) && echo '  [DRY RUN: nothing will be built, uploaded or written]' )"

# ------------------------------------------------------------- assertions
log "assertions"

# 1. Clean tree: only the version file and the release log may be dirty.
DIRTY="$(git -C "$REPO" status --porcelain --untracked-files=normal \
  | grep -v -E "^.. (${PUBSPEC_REL//./\\.}|${RELEASES_REL//./\\.})$" || true)"
if [[ -n "$DIRTY" ]]; then
  fail "working tree is not clean (only $PUBSPEC_REL and $RELEASES_REL may differ):
$DIRTY"
else
  log "  tree clean (apart from $PUBSPEC_REL / $RELEASES_REL)"
fi

# 2. D-54 gate 9a: the owner's "evet" must be on file as docs/approvals/9a-<build>.json (written by
#    approve.py, which records the owner's exact words). The build is only known after the version
#    plan below, so the check runs there (check_9a). RELEASES.md rows stay as a human log, not the gate.

# 3. Tooling.
command -v flutter >/dev/null || fail "flutter is not on PATH"
[[ -x "$PY" ]] || fail "release venv missing at $PY (python3 -m venv ~/.venvs/dosya-rontgen-release && ~/.venvs/dosya-rontgen-release/bin/pip install -r $HERE/requirements.txt)"

if want_ios; then
  [[ -n "$ASC_KEY_ID" && -n "$ASC_ISSUER_ID" ]] || fail "ASC_KEY_ID and ASC_ISSUER_ID must be set (App Store Connect API key)"
  command -v xcodebuild >/dev/null || fail "xcodebuild is not on PATH"
  [[ -f "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8" ]] \
    || fail "App Store Connect key AuthKey_${ASC_KEY_ID}.p8 is missing (downloadable only once)"
  [[ -f "$REPO/ios/ExportOptions.plist" ]] || fail "ios/ExportOptions.plist is missing"
  # A build without ITSAppUsesNonExemptEncryption=false sits in "Missing
  # Compliance" with no error anywhere. Check BEFORE a build number is burned.
  ENC="$(/usr/libexec/PlistBuddy -c 'Print :ITSAppUsesNonExemptEncryption' "$REPO/ios/Runner/Info.plist" 2>/dev/null || echo MISSING)"
  if [[ "$ENC" == "false" ]]; then
    log "  Info.plist: ITSAppUsesNonExemptEncryption = false"
  else
    fail "ITSAppUsesNonExemptEncryption in ios/Runner/Info.plist is '$ENC', must be false"
  fi
fi

if want_android; then
  [[ -n "$UPLOAD_SHA1" ]] || fail "UPLOAD_SHA1 must be set to the upload key SHA-1 (AA:BB:...)"
  [[ -x "$KEYTOOL" ]] || { command -v keytool >/dev/null && KEYTOOL="$(command -v keytool)"; } \
    || fail "keytool not found (expected $KEYTOOL)"
  # Default: the off-repo upload key (docs/store/android-signing.md). The password goes into the
  # environment only, never into a file in the repo and never onto argv or stdout.
  KS_DEFAULT="$HOME/.android-keystores/dosya-rontgen-upload.jks"
  KS_PASS_FILE="$HOME/.config/dosya-rontgen/android-keystore.txt"
  if [[ ! -f "$REPO/android/key.properties" && -z "${ANDROID_KEYSTORE_PATH:-}" \
        && -f "$KS_DEFAULT" && -f "$KS_PASS_FILE" ]]; then
    export ANDROID_KEYSTORE_PATH="$KS_DEFAULT" ANDROID_KEY_ALIAS="upload"
    ANDROID_KEYSTORE_PASSWORD="$(cat "$KS_PASS_FILE")"; export ANDROID_KEYSTORE_PASSWORD
    export ANDROID_KEY_PASSWORD="$ANDROID_KEYSTORE_PASSWORD"
  fi
  if [[ ! -f "$REPO/android/key.properties" && -z "${ANDROID_KEYSTORE_PATH:-}" ]]; then
    fail "no signing config: android/key.properties is missing and ANDROID_KEYSTORE_PATH is unset (Gradle would silently fall back to the debug key)"
  fi
  [[ -f "$PLAY_SERVICE_ACCOUNT_JSON" ]] || fail "Play service-account JSON is missing at $PLAY_SERVICE_ACCOUNT_JSON"
fi

# ----------------------------------------------------------- version plan
log "working out the next version"
VERSION_ARGS=(--repo "$REPO" --platform "$PLATFORM")
(( NO_STORE )) && VERSION_ARGS+=(--no-store)
PY_VERSION="$PY"; [[ -x "$PY_VERSION" ]] || PY_VERSION="$(command -v python3)"

if (( REUSE_VERSION )); then
  VERSION_OUT="$("$PY_VERSION" "$HERE/version.py" "${VERSION_ARGS[@]}" --read)" \
    || die "version.py --read failed"
else
  VERSION_OUT="$("$PY_VERSION" "$HERE/version.py" "${VERSION_ARGS[@]}" --dry-run)" \
    || die "version.py failed (see error above; a store lookup crash is never treated as build 0)"
fi
VERSION_NAME="${VERSION_OUT%% *}"
BUILD_NUMBER="${VERSION_OUT##* }"
[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || die "version.py returned an unusable version: '$VERSION_OUT'"
log "  next: $VERSION_NAME+$BUILD_NUMBER"
# D-54 9a, forgery-resistant record for exactly this build.
APPROVAL_REL="docs/approvals/9a-${BUILD_NUMBER}.json"
if [[ -f "$REPO/$APPROVAL_REL" ]] && grep -q '"quote": *"[^"]\+' "$REPO/$APPROVAL_REL"; then
  log "  D-54: 9a approval on file ($APPROVAL_REL)"
else
  fail "no 9a approval for build $BUILD_NUMBER: $APPROVAL_REL is missing or has no quote. Ask the owner 'teste gonderelim mi?', then run: python3 scripts/release/approve.py 9a --build $BUILD_NUMBER --quote \"<owner's exact words>\" and re-run"
fi
[[ -n "$NOTES" ]] || NOTES="DosyaRöntgen $VERSION_NAME ($BUILD_NUMBER)"
RELEASE_NAME="$VERSION_NAME ($BUILD_NUMBER)"

IPA_DIR="$REPO/build/ios/ipa"
AAB="$REPO/build/app/outputs/bundle/release/app-release.aab"
SYMBOLS="build/symbols/$VERSION_NAME/$BUILD_NUMBER"

# ------------------------------------------------------------- dry run
if (( DRY_RUN )); then
  log "dry run: the real run would execute, in order"
  show "$PY_VERSION $HERE/version.py ${VERSION_ARGS[*]}      # writes only the version: line of $PUBSPEC_REL"
  show "cd $MOBILE && flutter pub get"
  if want_ios; then
    if (( SKIP_BUILD )); then
      show "(--skip-build: reuse the newest .ipa in $IPA_DIR)"
    else
      show "[if a simulator build exists] rm -rf $REPO/build $REPO/ios/build"
      show "flutter build ipa --release --obfuscate --split-debug-info=$SYMBOLS --export-options-plist=ios/ExportOptions.plist"
    fi
    show "cd ~ && xcrun altool --upload-app --type ios --file <ABSOLUTE ipa> --apiKey $ASC_KEY_ID --apiIssuer $ASC_ISSUER_ID   # one retry only on 'Defaults.properties'; exit text ignored"
    show "$PY $HERE/asc.py wait $VERSION_NAME $BUILD_NUMBER     # the real success test"
    [[ -z "$IOS_GROUPS" ]] || show "$PY $HERE/asc.py distribute $VERSION_NAME $BUILD_NUMBER --changelog '...' --groups '$IOS_GROUPS'"
  fi
  if want_android; then
    if (( SKIP_BUILD )); then
      show "(--skip-build: reuse $AAB)"
    else
      show "flutter build appbundle --release --obfuscate --split-debug-info=$SYMBOLS"
    fi
    show "'$KEYTOOL' -printcert -jarfile $AAB    # signer SHA-1 must be $UPLOAD_SHA1, never $DEBUG_SHA1"
    show "$PY $HERE/play.py upload $AAB --track $TRACK --release-name '$RELEASE_NAME' --notes '...'"
    show "$PY $HERE/play.py verify $BUILD_NUMBER --track $TRACK"
  fi
  show "git -C $REPO add $PUBSPEC_REL $RELEASES_REL     # staged only; the commit is not made here"
  if (( FAILS )); then
    warn "dry run finished with $FAILS failed assertion(s) -- a real run would have stopped"
    exit 1
  fi
  log "dry run finished: all assertions passed"
  exit 0
fi

# -------------------------------------------------------------- real run
if (( REUSE_VERSION )); then
  log "reusing version $VERSION_NAME+$BUILD_NUMBER from pubspec"
else
  # Written before the build (Flutter reads it from pubspec), committed by the
  # lead only after the read-backs pass, so a failed upload never leaves a
  # committed version claiming a release that does not exist.
  "$PY_VERSION" "$HERE/version.py" "${VERSION_ARGS[@]}" >/dev/null \
    || die "version.py failed to write the version"
  # Re-read what was written; the number the build uses is the file's, not a guess.
  VERSION_OUT="$("$PY_VERSION" "$HERE/version.py" --repo "$REPO" --read)"
  VERSION_NAME="${VERSION_OUT%% *}"; BUILD_NUMBER="${VERSION_OUT##* }"
  RELEASE_NAME="$VERSION_NAME ($BUILD_NUMBER)"
  SYMBOLS="build/symbols/$VERSION_NAME/$BUILD_NUMBER"
  log "pubspec now at $VERSION_NAME+$BUILD_NUMBER"
fi

on_exit() {
  local code=$?
  if (( code != 0 )); then
    warn "release failed; $PUBSPEC_REL was left at $VERSION_NAME+$BUILD_NUMBER (uncommitted). Re-run with --reuse-version, or 'git checkout $PUBSPEC_REL' to discard."
  fi
}
trap on_exit EXIT

cd "$MOBILE"
log "flutter pub get"
flutter pub get >/dev/null

# ------------------------------------------------------------------- iOS
if want_ios; then
  if (( ! SKIP_BUILD )); then
    # A prior simulator run leaves simulator-arch frameworks in build/ and
    # ios/build; a later device archive can silently reuse them and only
    # fail at upload with opaque 91169/90087 errors. Clean when one exists.
    if find "$REPO/build" "$REPO/ios/build" -maxdepth 3 -name '*iphonesimulator*' 2>/dev/null | grep -q .; then
      log "iOS: simulator build found, cleaning build/ and ios/build"
      rm -rf "$REPO/build" "$REPO/ios/build"
    fi
    rm -f "$IPA_DIR"/*.ipa 2>/dev/null || true   # never pick up a stale ipa

    log "iOS: flutter build ipa"
    # Judge the artifact, not the exit code.
    flutter build ipa --release --obfuscate \
      --split-debug-info="$SYMBOLS" \
      --export-options-plist=ios/ExportOptions.plist \
      || warn "flutter build ipa exited non-zero; checking for the artifact anyway"
  fi

  IPA="$(ls -t "$IPA_DIR"/*.ipa 2>/dev/null | head -1 || true)"
  [[ -n "$IPA" && -f "$IPA" ]] || die "no .ipa produced in $IPA_DIR"
  IPA="$(cd "$(dirname "$IPA")" && pwd)/$(basename "$IPA")"
  log "iOS: uploading $(basename "$IPA")"

  # altool must run outside the project directory: from inside it intermittently
  # fails with `The file "Defaults.properties" couldn't be opened`. One retry
  # for exactly that message; its exit text is otherwise ignored (it can print
  # "Successfully uploaded" over a rejected binary and vice versa).
  upload_ipa() {
    ( cd "$HOME" && xcrun altool --upload-app --type ios --file "$IPA" \
        --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" 2>&1 ) || true
  }
  ALTOOL_OUT="$(upload_ipa)"
  printf '%s\n' "$ALTOOL_OUT" | tail -15
  if printf '%s' "$ALTOOL_OUT" | grep -q 'Defaults.properties'; then
    warn "altool hit the Defaults.properties glitch; retrying once"
    ALTOOL_OUT="$(upload_ipa)"
    printf '%s\n' "$ALTOOL_OUT" | tail -15
  fi

  log "iOS: waiting for App Store Connect to report build $BUILD_NUMBER as VALID"
  "$PY" "$HERE/asc.py" wait "$VERSION_NAME" "$BUILD_NUMBER" >/dev/null \
    || die "App Store Connect never reported $VERSION_NAME ($BUILD_NUMBER) as VALID; the upload is NOT confirmed"
  log "iOS: build $BUILD_NUMBER is VALID in App Store Connect"
  if [[ -n "$IOS_GROUPS" ]]; then
    "$PY" "$HERE/asc.py" distribute "$VERSION_NAME" "$BUILD_NUMBER" --changelog "$NOTES" --groups "$IOS_GROUPS"
  fi
fi

# --------------------------------------------------------------- Android
if want_android; then
  if (( ! SKIP_BUILD )); then
    rm -f "$AAB"
    log "Android: flutter build appbundle"
    flutter build appbundle --release --obfuscate \
      --split-debug-info="$SYMBOLS" \
      || warn "flutter build appbundle exited non-zero; checking for the artifact anyway"
  fi
  [[ -f "$AAB" ]] || die "no app bundle at $AAB"
  log "Android: built $(basename "$AAB") ($(du -h "$AAB" | cut -f1))"

  # Signer check: Gradle silently falls back to the debug key when the upload
  # keystore is not wired in, and Play only rejects it after the upload.
  SIGNERS="$("$KEYTOOL" -printcert -jarfile "$AAB" 2>&1 | grep -i 'SHA1:' | sed 's/.*SHA1: *//' | tr 'a-f' 'A-F' | tr -d ' ')"
  printf '%s\n' "$SIGNERS" | grep -qx "$UPLOAD_SHA1" \
    || die "AAB is not signed with the upload key $UPLOAD_SHA1 (signer SHA-1: ${SIGNERS:-none})"
  if printf '%s\n' "$SIGNERS" | grep -qx "$DEBUG_SHA1"; then
    die "AAB is signed with the DEBUG key $DEBUG_SHA1"
  fi
  log "Android: signer is the upload key"

  "$PY" "$HERE/play.py" upload "$AAB" --track "$TRACK" --release-name "$RELEASE_NAME" --notes "$NOTES" \
    || die "play.py upload failed"
  "$PY" "$HERE/play.py" verify "$BUILD_NUMBER" --track "$TRACK" \
    || die "Play does not list versionCode $BUILD_NUMBER on '$TRACK'; the upload is NOT confirmed"
fi

# ------------------------------------------------------------- stage only
# Only the version file and the release log. Flutter rewrites Podfile.lock,
# project.pbxproj and pubspec.lock on every build; those must never be
# committed from here -- hence no `git add -A`. The commit is the lead's.
trap - EXIT
git -C "$REPO" add "$PUBSPEC_REL" "$RELEASES_REL"
log "done: $VERSION_NAME+$BUILD_NUMBER ($PLATFORM -> $TRACK), verified by store read-back"
log "staged, not committed. Add the Version+build row to $RELEASES_REL, then:"
printf '    git -C %s add %s %s\n' "$REPO" "$PUBSPEC_REL" "$RELEASES_REL"
