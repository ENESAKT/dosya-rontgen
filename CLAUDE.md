# DosyaRöntgen

Offline, on-device file X-ray: tells what a file really is and why it looks risky, before you open it. Nothing is uploaded.

Course project: Siber Güvenliğe Giriş (Introduction to Cyber Security). Team: Enes AKTAŞ, Muhammed ELATRAŞ, Yasir. Flutter mobile app.

## Language
- Chat with teammates in **Turkish**.
- Everything that goes into a file, tool or git is **English**: code, comments, docs, commit messages, branch names.
  Exception: user-facing app strings live in the l10n files (Turkish and/or English as the app requires).

## Git rules
- One line conventional commits, no body: `git commit -m "feat: add login screen"` (`feat`, `fix`, `refactor`, `docs`, `chore`, `style`).
- Work on a feature branch (`feat/<topic>`, `fix/<topic>`), never on `main`. Push the branch; the repo owner reviews and merges.
- Never force-push. Pull `main` into your branch before asking for a merge.
- **Never commit secrets**: `.env.local`, API keys, keystores, `google-services.json` with server keys. Pass keys with
  `--dart-define=KEY=value` at build time, or keep them on a server. If a secret was committed by mistake, tell the owner at once.

## Gates (run before every commit)
```
flutter pub get
dart format --set-exit-if-changed .
flutter analyze
flutter test                  # only if test/ has tests
flutter build apk --debug     # before asking for a merge
```
`flutter analyze` does not catch layout problems: check UI changes on an emulator or device.

## Design source of truth
`design/` holds the approved HTML screens and their PNG exports. The screen in the app must match them.
If the design looks wrong, change the HTML first and get it approved; never fix a design problem only in Dart.

## Agents (in `.claude/agents/`)
- `scout`: find where something lives, read-only.
- `digest`: summarise one long document for a specific question.
- `impl-worker`: implement one fully briefed change, run gates, commit.
- `light-worker`: tiny, exactly specified edits (strings, renames, config).
- `checks`: run the gates and report only failures.
- `design-gate-worker`: make a screen match its PNG in `design/`.
- `security-lead`: read-only security review, ranked findings.
- `release-lead`: pre-release GO/NO-GO check.

## Skills (in `.claude/skills/`)
- `brainstorming`, `writing-plans`, `executing-plans`, `subagent-driven-development`: plan and build a feature step by step.
- `systematic-debugging`, `verification-before-completion`, `requesting-code-review`: find root causes, prove it works, review.
- `ui-ux-pro-max`, `frontend-design`, `design-system`, `design-to-code`: UI decisions and matching the design.
- `clean-code`, `i18n-localization`, `crafting-effective-readmes`: code style, translations, README.

The Dart/Flutter MCP server (`.mcp.json`) needs `dart` on your PATH; approve it when Claude Code asks.

## Where things are
Repo map:
- `lib/engine/` pure Dart analysis engine (no Flutter imports, runs with `dart run`): `signatures.dart` (magic-byte table),
  `zip_listing.dart` (central directory, list only), `ooxml.dart`, `ole2.dart`, `pdf_scan.dart`, `filename_tricks.dart`,
  `html_scan.dart`, `apk_manifest.dart` (AXML), `hashes.dart`, `verdict.dart` (Finding/Verdict), `analyzer.dart` (orchestrator).
- `lib/main.dart` app shell (Turkish locale); screens come from `design/` as they are approved.
- `samples/make_samples.py` generates harmless demo files into `samples/out/` (`_manifest.json` holds expected verdicts).
- `tool/demo.dart` runs the engine over the samples: `dart run tool/demo.dart [-v] [paths]`.
- `docs/research.md` sourced build research; `docs/design/` design hand-off notes.
- `android/` has ACTION_SEND / ACTION_VIEW intent filters and no storage permission; iOS Share Extension steps are in README.

How to run: `flutter pub get`, `flutter run`; engine only: `dart run tool/demo.dart`.
There is NO test suite by owner decision: do not add `test/` or unit tests. Verify with `flutter analyze`, `dart run tool/demo.dart`
and `flutter build apk --debug`.

## Engine rules
- **Never extract** archive entries to disk. List them; inflate member heads only in memory, with hard caps (64 KB per member, 5 MB total).
- **Never upload** a file or its content. The only network use allowed is a hash-only lookup the user starts (VirusTotal link or own key).
- **Never say "güvenli" / "safe"**. The best result is "Kırmızı bayrak bulunamadı" (no red flags found); this is not an antivirus.
- Findings carry evidence (offset + bytes, or entry path) and a Turkish reason a non-expert understands.
- Sample files with Zip Slip paths are built only inside `samples/` and are never unpacked.
