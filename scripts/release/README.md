# DosyaRöntgen release tooling

Store release without fastlane. Success is always judged by a read-back from the
store API, never by a build or upload tool's exit code.

| File | Does |
|---|---|
| `release.sh` | Orchestrates assertions, version bump, build, upload, verification |
| `version.py` | `0.1.0+YYMMDDNN` build number; touches only the `version:` line of `pubspec.yaml` |
| `asc.py` | App Store Connect: `check`, `latest-build`, `wait`, `distribute`, `groups`, `create-group`, `add-tester`, `profile-install` |
| `play.py` | Google Play: `tracks`, `latest`, `upload`, `verify` |

## One-time setup

```
python3 -m venv ~/.venvs/dosya-rontgen-release
~/.venvs/dosya-rontgen-release/bin/pip install -r scripts/release/requirements.txt
```

Needs: `~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8` (with `ASC_KEY_ID` and `ASC_ISSUER_ID` exported),
`~/.config/dosya-rontgen/play-publisher.json` (override with `PLAY_SERVICE_ACCOUNT_JSON`),
`UPLOAD_SHA1` exported (SHA-1 of this app's Android upload key, checked against the built AAB),
and the Android upload keystore wired through `mobile/android/key.properties` or `ANDROID_KEYSTORE_PATH`.
Override the interpreter with `RELEASE_PYTHON`.

## D-54 rule: no upload without the owner's "evet"

Before any upload, ask the owner "teste gonderelim mi?". Only after an explicit "evet", record a
`9a test` row in the gate log of `docs/RELEASES.md` (date, version+build, gate, track, the owner's quoted word).
`release.sh` refuses to run for real without such a row. Production ("herkese yolla", gate `9b`) is a separate
approval and never goes through `release.sh`: `--track` accepts only `internal`, and `play.py` refuses
`--track production` unless `ALLOW_PRODUCTION=1`.

## Usage

```
scripts/release/release.sh --platform both --dry-run            # every assertion, prints commands, writes nothing
scripts/release/release.sh --platform both --notes "what testers should try"
scripts/release/release.sh --platform ios                       # TestFlight only
scripts/release/release.sh --platform android                   # Play internal only
```

Flags: `--track internal` (only value), `--dry-run`, `--skip-build` (reuse the existing .ipa/.aab, pair with
`--reuse-version`), `--no-store` (offline build number), `--repo DIR`.

Builds use `--flavor prod --release --obfuscate --split-debug-info=build/symbols/<build>` and
`--dart-define-from-file=env/test.json` (override with `DART_DEFINE_FILE`, path relative to `mobile/`).

What a real run does:

1. Asserts the tree is clean (only `pubspec.yaml` and `docs/RELEASES.md` may differ), a `9a` gate row exists,
   `ITSAppUsesNonExemptEncryption` is `false` in `Info.plist`, tooling and keys are present.
2. `version.py` picks `max(today YYMMDD00+1, highest ASC build+1, highest Play versionCode+1)` and writes the version line.
3. iOS: `flutter build ipa`, `altool` upload (one retry on `Defaults.properties`), then `asc.py wait` for the EXACT build
   number to reach VALID (a PROCESSING build is invisible in `/v1/builds`).
4. Android: `flutter build appbundle`, `keytool` asserts the upload-key SHA-1 (and not the debug key), `play.py upload`,
   then `play.py verify` reads the track back.
5. Stages `pubspec.yaml` and `docs/RELEASES.md` and prints the `git add` line. It never commits or pushes.

Useful by hand: `asc.py check` (read-only preflight), `asc.py profile-install <name>` (installs a provisioning profile
into both Xcode profile folders), `play.py tracks` (read-only track listing).
