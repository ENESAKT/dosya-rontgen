# DosyaRöntgen

An offline, on-device file X-ray for Android and iOS. Share or pick any file and DosyaRöntgen tells you what it
**really** is (by its bytes, not its name), lists the red flags it can see and explains each one in plain Turkish,
**without opening, running, extracting or uploading** the file.

Course project: Siber Güvenliğe Giriş (Introduction to Cyber Security). Team: Enes AKTAŞ, Muhammed ELATRAŞ, Yasir.

> Not an antivirus. Static checks only. "Kırmızı bayrak bulunamadı" (no red flags found) never means "safe".

## Checks

| Check | How | Evidence shown |
|---|---|---|
| Real type vs extension | Data-driven magic-byte table with offsets (ISO at `0x8001`, LNK at 4, PE via `PE\0\0`), text sniffing for HTML/SVG/scripts | offset + first bytes |
| Zip Slip | ZIP central directory: `../`, absolute path, drive letter, NUL | entry path |
| Zip bomb | Declared size / file size > 100, > 1 GiB, overlapping local entries | ratio, entry |
| Symlinks, encrypted entries | Unix mode bits in the external attributes, general-purpose flag bit 0 | entry path |
| Nested executables, double extension in archives | Member name and member magic (bounded in-memory inflate: 64 KB per member, 5 MB total) | entry path |
| Office macros (OOXML) | `vbaProject.bin` by name, OLE magic on any other member, `[Content_Types].xml` macro types | entry path |
| Remote template injection | `.rels` with `attachedTemplate` + external http(s)/UNC target | entry path |
| Legacy Office macros | Minimal CFB directory walk: `VBA` storage with `dir` + `_VBA_PROJECT` | storage path |
| PDF active content | pdfid-style name tokens with `#xx` decoding: `JavaScript`, `JS`, `OpenAction`, `AA`, `Launch`, `EmbeddedFile`, `URI` | keyword + offset |
| APK | Binary AndroidManifest reader (AXML): package, permissions, risky combinations, hidden DEX | package, permission names |
| File name tricks | RTLO U+202E and other bidi controls, zero-width characters, double extension, whitespace padding | revealed name `[RLO]` |
| HTML/SVG smuggling | Blob + `download` + `atob`/base64, data URIs, script in SVG | offset |
| Disk images | ISO 9660 magic | offset + bytes |
| Fingerprint | MD5, SHA-1, SHA-256 in one streaming pass | hashes |

Three verdicts: `kirmizi` (any high finding), `dikkat` (medium or low), `bulunamadi` (nothing found).

## Architecture

```
lib/engine/   pure Dart (no Flutter imports) so it also runs under `dart run`
  signatures.dart  zip_listing.dart  ooxml.dart  ole2.dart  pdf_scan.dart  filename_tricks.dart
  html_scan.dart   apk_manifest.dart hashes.dart  verdict.dart  analyzer.dart  source.dart
lib/main.dart  app shell (Turkish locale); screens follow the approved designs
samples/       harmless sample generator + generated samples
tool/demo.dart engine demo / table
docs/          research.md, design/
```

The engine reads through a `FileSource` (random access), so large files are never loaded whole. Every finding is
`Finding {id, severity, titleTr, reasonTr, evidence{offset, bytesHex | entryPath}}`.

Packages (pinned): receive_sharing_intent 1.9.0 (Apache-2.0), file_picker 13.3.2 (MIT), crypto 3.0.8, convert 3.1.2,
url_launcher 6.3.3, share_plus 13.3.1, path_provider 2.1.6, in_app_purchase 3.3.1 (BSD-3), intl 0.20.3,
sqflite 2.4.5 (BSD-2). History uses sqflite: a handful of rows, no code generation, minimal setup; drift would
add `build_runner` for no gain here.

## Run

```
flutter pub get
flutter run                       # the app (placeholder home for now)
dart run tool/demo.dart           # engine over samples/out, prints a table (add -v for evidence)
dart run tool/demo.dart some.apk  # any file or folder
python3 samples/make_samples.py   # regenerate samples (add --eicar for the antivirus test string)
```

Gates before a commit: `flutter analyze`, `dart run tool/demo.dart`, `flutter build apk --debug`.
There is no test suite by decision; the demo table with expected verdicts (`samples/out/_manifest.json`) is the check.

## Samples are harmless

`samples/make_samples.py` builds files that only reproduce the structure a check looks for. None can run.
The zip samples contain `../` paths: **never unzip them**, only list (`unzip -l`) or open them in DosyaRöntgen.
`kargo.pdf` is a tiny ZIP with a hand-built binary manifest, not a real APK. The EICAR test string is generated on
demand (`--eicar`) and git-ignored because antivirus software may flag it.

## Receiving files

- Android: `AndroidManifest.xml` declares `ACTION_SEND`, `ACTION_SEND_MULTIPLE` and `ACTION_VIEW` (`content`, `*/*`).
  No storage permission: files arrive as `content://` URIs and are read as streams; copies are deleted after the scan.
- iOS: needs a Share Extension, which is an Xcode target and was NOT created from the command line. Steps
  (from the receive_sharing_intent 1.9.0 README):
  1. Xcode > File > New > Target > Share Extension (name "Share Extension"), same deployment target as Runner.
  2. Enable the App Groups capability on Runner and on the extension; set `CUSTOM_GROUP_ID` (e.g. `group.com.enesakt.dosyaRontgen`) in both build settings.
  3. Share Extension `Info.plist`: `AppGroupId`, `NSExtensionActivationSupportsFileWithMaxCount`, main storyboard, `com.apple.share-services`.
  4. Runner `Info.plist`: `AppGroupId` and URL scheme `ShareMedia-$(PRODUCT_BUNDLE_IDENTIFIER)`. Do not add the photo-library usage text; we never read photos.
  5. `ShareViewController` subclasses `RSIShareViewController`; adopt `UISceneDelegate` as the package README says.
  6. The package requires Swift Package Manager (no CocoaPods).
  Unverified: `CFBundleDocumentTypes` / `LSSupportsOpeningDocumentsInPlace` for "Open in", and whether `file_picker` offers arbitrary files on iOS.

## VirusTotal policy

The app never uploads a file. v1 shows the hashes and opens `https://www.virustotal.com/gui/file/<sha256>` in the browser
(the user does the lookup; this reveals to VirusTotal that this exact file exists). Optional later: a "bring your own key"
setting, key kept in secure storage, hash-only request on a user tap. No shared key is embedded: the Public API forbids
commercial use and shared keys are extractable.

## Team and proposed areas

| Person | Area |
|---|---|
| Enes AKTAŞ | Idea, design, app UI (screens, onboarding, history, share intake) |
| Muhammed ELATRAŞ | Parsers: archive (ZIP), Office (OOXML, OLE2), PDF |
| Yasir | Samples, threat model, presentation demo |

Workflow: one-line conventional commits, feature branches, no force-push, never commit secrets (see `CLAUDE.md`).

## Open risks (from `docs/research.md`)

- VirusTotal terms on embedding keys and proxying were not readable; keep the link-only approach.
- Apple Info.plist keys and `file_picker` behaviour for arbitrary files on iOS are unverified.
- AXML element codes, ZIP symlink bits, OLE macro storage names and the exact `attachedTemplate` URI are implemented
  from memory of the specs; keep checking them against AOSP `ResourceTypes.h`, Info-ZIP, MS-OVBA and ECMA-376.
- False positives (JARs/APKs legitimately hold executables and `.dex`; allow-lists per container exist but are small).
- False negatives: compressed PDF object streams, password-protected archives, Excel 4.0 macros, polyglots, zero-days.
  The wording must never promise safety.
- Time: own parsers are the real effort; OLE detection is directory-name scan only (no VBA source analysis).

## TODO

- App screens (home, scan, result, evidence, archive, history, settings, privacy) from the approved designs.
- Wire `receive_sharing_intent`, `file_picker`, history (sqflite), delete-after-scan, settings.
- iOS Share Extension (Xcode, see above); purchase path (`in_app_purchase`) to be decided with the course scope.
- APK: resource-id values (`resources.arsc`) and signature scheme checks; LNK argument rules; Excel 4.0 macros.
