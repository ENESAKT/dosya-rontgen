# DosyaRöntgen - build research (2026-11-03)

Scope: Flutter (Android + iOS) app that tells the user what a file REALLY is, without opening it, offline and deterministic, and explains why. Course: Introduction to Cyber Security. Approved topic: "mobile app that detects malicious files before they are opened".
Concept source: `Factory/ideas/20Proj20X/enes/96-dosya-rontgen/dosya-rontgen.md` (read-only archive).
Convention: every fact has a URL I opened this session. `UNVERIFIED` = not confirmed on a page I opened (from memory or inference). `DESIGN` = my recommendation, not a sourced fact.

---

## 1. True-type detection (magic bytes)

### 1.1 Signature table (verified)
Source for all rows unless noted: https://en.wikipedia.org/wiki/List_of_file_signatures

| Type | Bytes (offset 0 unless noted) |
|---|---|
| PDF | `25 50 44 46 2D` (`%PDF-`) |
| ZIP (also OOXML, APK, JAR, IPA, EPUB, ODF) | `50 4B 03 04`; empty `50 4B 05 06`; spanned `50 4B 07 08` |
| OLE2 / CFB (.doc .xls .ppt .msi, encrypted OOXML) | `D0 CF 11 E0 A1 B1 1A E1` |
| RAR 4 / RAR 5 | `52 61 72 21 1A 07 00` / `52 61 72 21 1A 07 01 00` |
| 7z | `37 7A BC AF 27 1C` |
| ELF | `7F 45 4C 46` |
| PE / DOS MZ (.exe .dll .scr .sys) | `4D 5A` (PE proper needs the `PE\0\0` header at the offset stored in the DOS header: DESIGN/UNVERIFIED on that page) |
| Mach-O 32/64 | `FE ED FA CE` / `FE ED FA CF`; byte-reversed `CE FA ED FE` / `CF FA ED FE` |
| Mach-O fat/universal | `CA FE BA BE` - SAME bytes as a Java class file; disambiguate by the next 4 bytes (small count = fat) - UNVERIFIED, DESIGN |
| ISO 9660 | `43 44 30 30 31` ("CD001") at offsets 0x8001 / 0x8801 / 0x9001 |
| PNG | `89 50 4E 47 0D 0A 1A 0A` |
| JPEG | `FF D8 FF` (+ E0/E1/DB/EE) |
| GIF | `47 49 46 38 37 61` / `47 49 46 38 39 61` |
| gzip | `1F 8B` |
| DEX (Dalvik) | `64 65 78 0A 30 33 35 00` (version digits vary, "dex\n0NN\0") |
| RTF | `7B 5C 72 74 66 31` |
| SQLite | `53 51 4C 69 74 65 20 66 6F 72 6D 61 74 20 33 00` |

Not on that page:
- LNK (Windows shortcut): header is 0x4C bytes. First 4 bytes `4C 00 00 00` (HeaderSize MUST be 0x0000004C), followed by CLSID 00021401-0000-0000-C000-000000000046 (on-disk bytes `01 14 02 00 00 00 00 00 C0 00 00 00 00 00 00 46`: byte order is DESIGN, derived from standard GUID layout). Source: https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-shllink/c3376b21-0931-45e4-b2fc-a48ac0e60d15
- HTML / SVG / JS / script text has no magic bytes. Detect by sniffing the first ~1 KB (case-insensitive `<!doctype html`, `<html`, `<svg`, `<script`, `#!`): DESIGN. Always report "text-based, content sniffed", not "certain".
- Windows-targeted file types matter even though the phone cannot run them: files reach the phone and are forwarded to PCs (the realistic threat model).

### 1.2 Dart packages and limits
- `mime` 2.1.0 (published ~2 months before 2026-11-03, publisher tools.dart.dev): `lookupMimeType(name, headerBytes: ...)` uses a built-in resolver with "the most common" extensions and magic numbers; custom `addMagicNumber`. The page does not list the supported magic numbers and `headerBytes` takes priority over extension. Too coarse for us (no PE/ELF/Mach-O/OLE disambiguation, no ZIP-flavour split). https://pub.dev/packages/mime
- `file_magic_number` 2.1.0 (~3 months old): 32 types incl. ZIP, RAR, 7Z, PDF, ELF, EXE, DOCX/XLSX/PPTX (they share the ZIP signature, so it cannot tell them apart by bytes), HTML, SVG; runtime `registerCustomType()`; page mentions no offset support (so no ISO at 0x8001). https://pub.dev/packages/file_magic_number
- Decision (DESIGN): write our own signature table (data-driven list of `{id, offset, bytes, mask}` plus "container refiners"). It is ~100 lines, gives offsets (ISO), and lets every hit carry evidence (offset + bytes) for the "why" screen. Use `mime`/`file_magic_number` for nothing except maybe a fallback label.
- Container refiners (DESIGN): ZIP -> look at member names: `[Content_Types].xml` + `word/` = docx/docm, `xl/` = xlsx, `ppt/` = pptx; `AndroidManifest.xml` + `classes*.dex` = APK; `Payload/*.app/Info.plist` = IPA; `META-INF/MANIFEST.MF` = JAR; `mimetype` first entry = EPUB/ODF. OLE2 -> root-level streams `WordDocument` (doc), `Workbook`/`Book` (xls), `PowerPoint Document` (ppt), `EncryptionInfo`+`EncryptedPackage` (password-protected OOXML, see https://learn.microsoft.com/en-us/openspecs/office_file_formats/ms-offcrypto/3c34d72a-1a61-4b52-a893-196f9157f083 for the format name; stream names UNVERIFIED on that page).
- Reference tool using the same approach: Detect It Easy (MIT, desktop only, signatures in a small JS pattern language, identifies APK/IPA as targets) https://github.com/horsicq/Detect-It-Easy . Good for comparing our results on the demo files.

---

## 2. Deterministic per-type deep checks

### 2.1 ZIP family (zip, jar, apk, ipa, ooxml)
Parse the End Of Central Directory + Central Directory ourselves instead of decoding with `archive`:
- `archive` 4.6.0 supports zip/tar/gzip/bzip2/xz/zstd, `isSymbolicLink`, encrypted zip with password, but not RAR/7z; the page does not document reading the central directory without extracting, nor size/compression fields. https://pub.dev/packages/archive . DESIGN: own CD parser (list-only, never inflates) is safer (no zip-bomb exposure) and ~150 lines.
- Spec facts (APPNOTE 6.3.10, https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT): local header `0x04034b50`, central directory header `0x02014b50`, EOCD `0x06054b50`, ZIP64 EOCD `0x06064b50`/locator `0x07064b50`; general-purpose bit 0 = encrypted, bit 3 = data descriptor, bit 11 = UTF-8 names; "version made by" high byte 3 = UNIX; paths MUST NOT have a drive letter or leading slash and MUST use `/`. External attributes are host-dependent and the Unix mode layout is not given there (symlink = mode `0o120000` in the high 16 bits of external attrs when host=3: UNVERIFIED, standard Info-ZIP convention).

Rules and thresholds (thresholds are DESIGN):
| Rule | Detection | Risk |
|---|---|---|
| Zip Slip | entry name contains `../` or `..\` segment, starts with `/` or `\`, has `C:` drive, or contains NUL | High. Affects tar, zip, jar, war, cpio, apk, rar, 7z; archives with such names must be crafted by hand because normal tools do not create them. https://security.snyk.io/research/zip-slip-vulnerability |
| Symlink entry | host=3 and mode type = symlink | Medium/High |
| Zip bomb | sum(uncompressed)/compressed > 100 (note deflate max is 1032:1 so recursion is what explodes), total uncompressed > e.g. 1 GiB, nested archives, and OVERLAPPING local-header ranges (easy to detect in a parser) | High. https://en.wikipedia.org/wiki/Zip_bomb (42.zip = 42 KB -> 4.5 PB; overlap bomb 42 KB -> 5.4 GB) |
| Encrypted entries | GP bit 0 set | Info: "contents hidden from scanners" |
| Nested executables | member magic/extension is PE/ELF/Mach-O/DEX/`.apk/.exe/.scr/.bat/.cmd/.ps1/.vbs/.js/.jse/.wsf/.lnk/.msi/.jar/.hta` | Medium/High |
| Double extension inside | name matches `\.(pdf|docx?|xlsx?|jpg|png|txt)\.(exe|scr|bat|cmd|js|vbs|lnk|apk)$` | High |
| Counts | entry count > 10,000 or name length > 255 | Low/Medium |
Only read the first N bytes of members (magic check) with a hard cap on bytes inflated (e.g. 64 KB per member, 5 MB per file) so the scanner itself cannot be bombed. Zip bomb mitigation advice (limit recursion depth, sandbox time/memory): same Wikipedia page.

### 2.2 OOXML (docx/xlsx/pptx and macro-enabled docm/xlsm/pptm)
- Macro presence: member `*/vbaProject.bin`. olevba does NOT match the name; it checks every zip member's first bytes against the OLE magic, so a renamed OLE payload is still caught. https://raw.githubusercontent.com/decalage2/oletools/master/oletools/olevba.py (read via summarizer; partial). Flat OPC XML is searched for a part with content type `application/vnd.ms-office.vbaProject` (same source). DESIGN: do both: name match + OLE magic on every member + content-types check.
- Extension/content mismatch: `.docx` extension but `[Content_Types].xml` declares `...macroEnabled.main+xml` (string from my test file, UNVERIFIED on a spec page) -> "named docx, is docm".
- Template injection: `word/_rels/settings.xml.rels` (or any `.rels`) with a `Relationship` of `Type=".../attachedTemplate"` and `TargetMode="External"` and an http(s)/UNC target. MITRE T1221 confirms the technique (Chaes changed the template target in settings.xml to a download URL) but does not name `attachedTemplate` or the file path: https://attack.mitre.org/techniques/T1221/ . The exact relationship type string is UNVERIFIED on a page I opened; I used `http://schemas.openxmlformats.org/officeDocument/2006/relationships/attachedTemplate` in the test sample below (standard OPC naming, confirm against ECMA-376 Part 1 before the demo). Also flag any `TargetMode="External"` of type `oleObject`/`hyperlink` to a UNC path (`\\host\share`) - UNVERIFIED rule, DESIGN.
- Other: `activeX/`, `embeddings/` (OLE objects), `*.bin` unknown, DDE fields (`DDEAUTO` in document.xml) - DESIGN, UNVERIFIED.
- Platform context: Microsoft blocks internet-origin macros by default only on Windows Office, not Mac/Android/iOS/web: https://learn.microsoft.com/en-us/microsoft-365-apps/security/internet-macros-blocked . MOTW applies to NTFS only (same page). Therefore forwarding a docm from a phone to a Windows PC through a channel that strips MOTW is the risk we explain.

### 2.3 Legacy OLE2 macros (.doc/.xls/.ppt)
How olevba decides (https://raw.githubusercontent.com/decalage2/oletools/master/oletools/olevba.py):
- `find_vba_projects`: any storage whose name ends with `VBA` (case-insensitive); parent = `vba_root`; valid only if it also holds a `PROJECT` stream, `VBA/_VBA_PROJECT` stream and `VBA/dir` stream.
- `detect_vba_macros`: also scans every directory entry (even orphans) for the byte pattern `Attribut\x00` (compressed VBA source start).
- `dir` stream is MS-OVBA compressed; decompress requires first byte `0x01`; MODULE records give stream names; code is in `VBA/<module>` after a text offset.
- Classification keywords (AutoExec / Suspicious lists) exist in olevba but I could not read the lists (not in the fetched slice): UNVERIFIED. Typical entries (AutoOpen, Document_Open, Workbook_Open, Shell, CreateObject, WScript.Shell, URLDownloadToFile) are DESIGN/UNVERIFIED.
- DESIGN for Dart: implement a minimal Compound File reader (header, DIFAT/FAT, mini-FAT, directory entries - names are UTF-16LE). Presence rule = storage "VBA" with children `dir` and `_VBA_PROJECT`, OR `Macros` storage (Word 97) / `_VBA_PROJECT_CUR` (Excel) - the latter two names UNVERIFIED. Keep v1 to "macro present" (no source decompression), as the concept doc already says; optional v2: MS-OVBA decompress + keyword list (the olevba flow above).
- Excel 4.0 (XLM) macros live in BIFF sheets, not VBA: olevba-style VBA detection misses them. UNVERIFIED here; state as a known limit.

### 2.4 PDF
Reference: Didier Stevens' pdfid counts these keywords: `obj endobj stream endstream xref trailer startxref /Page /Encrypt /ObjStm /JS /JavaScript /AA /OpenAction /JBIG2Decode /RichMedia /Launch /XFA`; it also treats `/AcroForm` and `/EmbeddedFile` as relevant. It handles `#xx` hex-obfuscated names (`/JBIG#32Decode` counted as obfuscated). `/OpenAction`/`/AA` + JavaScript = "very suspicious". It is a string scanner, so false positives are expected (a text file starting with `%PDF` that mentions the words is flagged). https://blog.didierstevens.com/programs/pdf-tools/ (first 100k chars of page read). `/URI` is not in pdfid's list there; treat as informational (DESIGN).
Algorithm (DESIGN): read file in 1 MB chunks (no PDF render), normalise names by decoding `#XX` inside a `/Name` token, count keywords, record first byte offsets as evidence. Risk: JS or Launch or OpenAction/AA+JS => High; EmbeddedFile => Medium (list file name if in clear); `/ObjStm` => note "objects hidden in compressed streams, counts are lower bounds" (keywords inside compressed streams are invisible without inflate; optionally inflate ObjStm with caps); `/Encrypt` => Info. Honest limit: obfuscation inside compressed object streams can hide keywords.

### 2.5 APK
- Manifest is compiled binary XML (AXML); plain-text read does not work. Android docs describe the manifest content (components, permissions, package) https://developer.android.com/guide/topics/manifest/manifest-intro but that page does not describe the binary encoding.
- AXML format is "not documented apart from AOSP source" (ResourceTypes.h/.cpp); chunk types seen: RES_XML_TYPE 0x0003, STRING_POOL 0x0001, START_NAMESPACE 0x0100, END_NAMESPACE 0x0101, RESOURCE_MAP 0x0180; string pool = header + offset array + strings (UTF-16LE or UTF-8) - from search results summarised at https://github.com/relikd/AndroidXML (Swift parser) and https://pkg.go.dev/github.com/hacknode/androidbinary (Go). START_ELEMENT 0x0102 / END_ELEMENT 0x0103: UNVERIFIED (not confirmed in results).
- Dart: pub.dev search for an AXML/manifest parser returned nothing. Feasible to write: read chunk headers, string pool, then walk START_ELEMENT chunks and collect attribute (name index, typed value) for `manifest@package`, `uses-permission@name`, `application`, `activity`. ~200-300 lines (DESIGN). Permission names appear as strings in the pool; a cheap fallback is to scan the pool for `android.permission.*`.
- Flags (DESIGN): dangerous permission combos (SMS + BIND_ACCESSIBILITY_SERVICE + REQUEST_INSTALL_PACKAGES + SYSTEM_ALERT_WINDOW), `.dex` outside `classes*.dex` (e.g. disguised as `icon.png`; technique described at https://hackerdna.com/daily-hack/the-dex-header ), native `.so` in assets, v1-only signature (`META-INF/*.RSA`) vs APK Signing Block (UNVERIFIED rule).
- Package-name display must stay neutral: "claims to be `com.xyz`" - we cannot verify authenticity offline.

### 2.6 Filename tricks
- RTLO U+202E makes `March 25 \u202Excod.scr` display as `March 25 rcs.docx`; `photo_high_re\u202Egnp.js` shows as `photo_high_resj.png`. Used by BlackTech, BRONZE BUTLER, Ke3chang etc. MITRE says it cannot be easily prevented, detection is the defence. https://attack.mitre.org/techniques/T1036/002/
- Rule (DESIGN): flag any of U+202A-U+202E, U+2066-U+2069 (bidi controls: range itself UNVERIFIED on page, standard Unicode) and zero-width U+200B-U+200F, U+FEFF in the name; render the name with the control character shown as a visible marker `[RLO]` and show the "real" order.
- Double extension: last two dot segments, first in a "document/media" set, last in an "executable/script" set. Padding: 20+ consecutive spaces (or `\u00A0`/`\u3164`) before the final extension, or total name > 100 chars: DESIGN. Android `content://` URIs give `DISPLAY_NAME`, which "is provider-specific, and might not necessarily be the file name" - https://developer.android.com/training/data-storage/shared/documents-files (so show it as "name as the sender app reports it").

### 2.7 HTML / SVG / JS
- HTML smuggling (T1027.006): payload hidden in HTML/JS Blobs or Data URLs, assembled and saved with HTML5 `download` / `msSaveBlob`; examples: APT29 (ISO inside HTML), EnvyScout, QakBot. https://attack.mitre.org/techniques/T1027/006/ . "SVG Smuggling" is listed there as sub-technique T1027.017 but with no detail (UNVERIFIED details).
- Rules (DESIGN, sniff first 2 MB as text): `new Blob(`, `createObjectURL`, `msSaveBlob`, `a.download =`, `atob(` + large base64 literal (> 50 KB), `data:application/octet-stream;base64`, `<script` inside `.svg`, `onload=` on `<svg>`, `<iframe`, `<meta http-equiv=refresh>`, `eval(`/`unescape(`/`String.fromCharCode` density. Risk: Blob+download+base64 => High.

### 2.8 LNK
Header = 0x4C bytes + CLSID (see 1.1). After the header come optional LinkTargetIDList, LinkInfo, StringData (including command-line arguments and icon location), ExtraData; ExtraData ends with a TerminalBlock < 4. Source: https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-shllink/c41e062d-f764-4f13-bd4f-ea812ab9a4d1 and the header page above. DESIGN rules: LinkFlags HasArguments and target ending in `cmd.exe`/`powershell.exe`/`mshta.exe`/`wscript.exe`, args length > 260, icon location pointing to a document icon (`shell32.dll` index for pdf/doc) while the target is an executable. Parsing StringData needs the LinkFlags bitfield (page ae350202-..., not opened: UNVERIFIED). Cheap v1: only "this is a shortcut, not a document" + show embedded printable strings containing `cmd`, `powershell`, `http`.

### 2.9 ISO / IMG and MOTW
MOTW is an NTFS alternate data stream; many container files do not support ADS, so files extracted/mounted from them may run without MOTW protections; ISO/VHD/VHDX/IMG named as abuse vectors (APT29, APT38, QakBot, TA505). Mitigation: disable auto-mount, block container types at gateways. https://attack.mitre.org/techniques/T1553/005/ . The page does not list which container formats propagate MOTW; do not claim it. Rule: ISO9660 magic at 0x8001 (or `.iso/.img/.vhd/.vhdx` extension) => "disk image: files inside may skip Windows download warnings" (Medium). Listing ISO contents offline (root directory records) is DESIGN/optional.

### 2.10 Honest risk model
Static checks only. "No findings" must never read as "safe". Use the three states from the concept doc but name the third "No red flags found" (not "Clean"). Add a banner: "Not an antivirus".

---

## 3. Hashes and lookup services

### 3.1 Hashing
Dart `crypto` package: `sha256`, `sha1`, `md5` with chunked input (`startChunkedConversion`), so a 500 MB file does not need to be in memory. (API from memory: UNVERIFIED, no page opened; the concept doc also lists it.) Compute all three in one streaming pass.

### 3.2 VirusTotal API v3 (verified 2026-11-03)
- Public API quota: 500 requests/day, 4 requests/minute. No monthly figure on the page. Free for anyone with a VirusTotal Community key. https://docs.virustotal.com/reference/public-vs-premium-api
- Terms on the same page: the Public API "must not be used in commercial products or services", nor in business workflows that do not contribute new files; do not register multiple accounts to evade limits. Premium has no per-minute/daily limits.
- Endpoint: `GET /files/{id}` where id = SHA-256, SHA-1 or MD5; header `x-apikey` required. https://docs.virustotal.com/reference/file-info (response fields not shown on that page; `last_analysis_stats` is UNVERIFIED there).
- The full Terms of Service page returned only its title (last updated 2025-12-23), so the clauses about embedding a key in a distributed app, proxying and attribution are UNVERIFIED: https://docs.virustotal.com/docs/terms-of-service
- Consequences (DESIGN):
  1. Embedding one shared key in an app distributed through stores => all users share 4/min and 500/day, the key is extractable, and a store app with a paid tier (the concept's Plus plan) is a commercial product => forbidden by the Public API terms. A pure course project distributed to a handful of testers is arguably non-commercial, but still key-sharing risk.
  2. A relay server of ours would proxy the user's hash: allowed or not is UNVERIFIED (ToS unread); it also adds a server and breaks "nothing leaves the device".
  3. Recommendation: v1 = copy hash + open `https://www.virustotal.com/gui/file/<sha256>` in the browser (the user does the lookup; URL pattern UNVERIFIED, test before demo). Optional v1.1 = "bring your own key" field in Settings (key kept in secure storage, hash-only request, user-initiated button "Check this hash"). The hash-only query uploads no file (also stated in the concept doc source https://docs.virustotal.com/reference/overview ).
  4. Privacy note: a hash lookup reveals to VT that this exact file exists on the device; say so in the UI.

### 3.3 MalwareBazaar (abuse.ch)
- `POST https://mb-api.abuse.ch/api/v1/` with form `query=get_info&hash=<sha256|sha1|md5>`; header `Auth-Key` is REQUIRED for every call (free from the abuse.ch Authentication Portal); errors `hash_not_found`, `illegal_hash`, `no_hash_provided`; response includes hashes, `file_name`, `signature`, `tags`, `first_seen`, `last_seen`. Rate limits for hash queries not stated ("fair use"); commercial/for-profit use "may require a paid subscription"; use requires agreeing to abuse.ch ToS. https://bazaar.abuse.ch/api/
- Fit: a hit means "known malware sample" (positive-only database, a miss is meaningless). Better terms for a student project than VT, but same key problem (key on device vs server). Same BYO-key approach. Treat as optional v2.

---

## 4. How a file reaches the app

### 4.1 Android
- Picker (no storage permission): Storage Access Framework `ACTION_OPEN_DOCUMENT` / `CATEGORY_OPENABLE`, "doesn't require any system permissions"; returns a `content://` URI; read through `ContentResolver.openInputStream`/`openFileDescriptor`; do it on a background thread; `DISPLAY_NAME` is provider-specific; `Android/data` and `Android/obb` are not selectable on API 30+. https://developer.android.com/training/data-storage/shared/documents-files
- Share / "Open with": declare `ACTION_SEND` (+ `SEND_MULTIPLE`) with `DEFAULT` category and `mimeType`; Google warns to avoid `*/*` unless you really handle any content, check incoming data (wrong MIME, huge size), process off the main thread, read `EXTRA_STREAM` via `IntentCompat.getParcelableExtra`. https://developer.android.com/training/sharing/receive . For "Open with" add `ACTION_VIEW` + `content` scheme + `*/*` (shown in the receive_sharing_intent README, below). Because our job IS "any file", `*/*` is justified; mention it in the store review notes.
- Flutter packages:
  - `file_picker` 13.3.2 (published ~21 hours before capture; Android, iOS, Linux, macOS, Web, Windows); iOS implementation described as using PHPickerViewController (iOS 14+); `withReadStream` removed in v13, use `PlatformFile.readAsByteStream()`; the page does not confirm SAF or UIDocumentPicker use for non-media. Check that picking "any file" on iOS goes through the document picker and not only the photo picker before relying on it. https://pub.dev/packages/file_picker
  - `receive_sharing_intent` 1.9.0 (verified publisher kasem.dev, ~4 months old, 157k downloads): iOS needs a Share Extension target, App Group on Runner+Extension, `CUSTOM_GROUP_ID`, `ShareViewController: RSIShareViewController`, URL scheme `ShareMedia-$(PRODUCT_BUNDLE_IDENTIFIER)`, iOS 13+, Swift Package Manager only; Android SDK 21+, Kotlin 2.4.0, `launchMode=singleTask`, filters for VIEW (content, `*/*`) and SEND/SEND_MULTIPLE; README lists `READ_EXTERNAL_STORAGE` (we should NOT add it: content URIs need no permission, it would trigger a store permission review - DESIGN). https://pub.dev/packages/receive_sharing_intent
  - `share_handler` 0.0.25 (~15 months old: stale) Android+iOS with Share Extension. https://pub.dev/packages/share_handler . Prefer `receive_sharing_intent`.
  - Watch-outs: shared files arrive as copies in the app cache (privacy: delete after scan, see section 7); a share can contain several files.
- Large file handling: always stream; never `readAsBytes` a whole file (DESIGN).

### 4.2 iOS
- Share Extension via the package above (requires App Group). Apple documentation pages I fetched returned only titles, so these are UNVERIFIED (from memory): "Open in"/share-sheet for documents needs `CFBundleDocumentTypes` + `LSItemContentTypes` (e.g. `public.data`) in Info.plist; `LSSupportsOpeningDocumentsInPlace` lets the app open the original instead of a copy; files outside the sandbox are security-scoped: `startAccessingSecurityScopedResource()` / `stopAccessingSecurityScopedResource()`. Verify against https://developer.apple.com/documentation/bundleresources/information-property-list/lssupportsopeningdocumentsinplace before coding. 
- iOS reality (concept doc): no browsing of other apps' files; user picks or shares. Mail/WhatsApp/Files "Share -> DosyaRöntgen" is the main path. Demo recommendation: Android first.

---

## 5. Safe demo samples (all harmless, generated locally)

I ran the first four scripts successfully on this Mac (Python 3 `zipfile`; results: `zipslip.zip` listed entries `foto1.txt`, `../evil.txt`, `/abs/evil2.txt`; `eicar.com.txt` = 68 bytes). Do NOT extract `zipslip.zip` with a tool that honours `../` (use `unzip -l` / our app only).

Script (put outside any untrusted dir, run with `python3 -I`):
```python
import zipfile
# R1 Zip Slip + absolute path
with zipfile.ZipFile('fotolar.zip','w') as z:
    z.writestr('foto1.txt','hello')
    z.writestr('../evil.txt','harmless marker')
    z.writestr('/abs/evil2.txt','x')
# R2 macro-enabled docx (NOT a working Office file; only the structure our rules look for)
ct=('<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="bin" ContentType="application/vnd.ms-office.vbaProject"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.ms-word.document.macroEnabled.main+xml"/></Types>')
with zipfile.ZipFile('fatura.docm','w') as z:
    z.writestr('[Content_Types].xml',ct)
    z.writestr('word/document.xml','<w:document xmlns:w="x"/>')
    z.writestr('word/vbaProject.bin',b'\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1'+b'\0'*64)   # OLE magic only, no code
    z.writestr('word/_rels/settings.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/attachedTemplate" '
      'Target="http://example.invalid/t.dotm" TargetMode="External"/></Relationships>')
# R3 PDF with OpenAction + JavaScript + obfuscated name (harmless alert)
open('kargo-bilgisi.pdf','wb').write(
 b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R/OpenAction 4 0 R>>endobj\n"
 b"2 0 obj<</Type/Pages/Count 1/Kids[3 0 R]>>endobj\n"
 b"3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\n"
 b"4 0 obj<</S/JavaScript/J#61vaScript 1/JS(app.alert\\('demo'\\))>>endobj\n"
 b"trailer<</Root 1 0 R>>\n%%EOF\n")
```
Shell, no Python needed:
- Renamed APK (R4): build any debug APK (`flutter build apk --debug` in a scratch project) then `cp app-debug.apk kargo.pdf` (the concept demo). No malware involved; the signal is `PK` + `AndroidManifest.xml` + `classes.dex`.
- Renamed EXE/ELF: `cp /bin/ls rapor.pdf` (Mach-O/ELF on the host) - harmless on a phone, shows the mismatch.
- EICAR (R5): the 68-byte string `X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*`; third char is capital O; file must be exactly 68 bytes (optional trailing whitespace up to 128 total). Official downloads: `eicar.com`, `eicar.com.txt`, `eicar.com.zip` (184 bytes), `eicar.com-2.zip` (308 bytes, nested). https://www.eicar.org/download-anti-malware-testfile/ . Use `printf '%s' 'X5O!...' > eicar.com.txt` (no newline). Our app can add a built-in rule "EICAR test string present" (substring match) - that is a legitimate demo of a signature DB and a hash lookup for its SHA-256. Warning: phone AV or Play Protect may delete it; test with AV off or keep it zipped.
- RTLO name (R6): in Python `open('March 25 \u202Excod.scr','wb').write(b'MZ'+b'\0'*64)` (MZ stub, not executable) - displays as `...rcs.docx`. Double extension (R7): `fatura.pdf.exe` containing `MZ...`.
- OLE macro (.doc/.xls) sample: building a genuine VBA project needs Office or LibreOffice; with LibreOffice installed: create a doc with a trivial macro (`Sub AutoOpen: End Sub`) and save as `.doc`. Alternative: use a public oletools test file (not opened; UNVERIFIED) or craft a CFB with the `VBA/dir` + `VBA/_VBA_PROJECT` + `PROJECT` storages via Python `olefile` (library not opened; UNVERIFIED). For the course demo the docm sample (R2) is enough.
- HTML smuggling (R8): a page with `new Blob([atob('SGVsbG8=')])`, `URL.createObjectURL`, `a.download='setup.txt'` - harmless text payload.
- ISO (R9): `hdiutil makehybrid -iso -o test.iso ./folder` on macOS.
Put the files in a repo folder `demo-samples/` with a generator script and a README stating they are harmless (important when you hand them to classmates and when store reviewers inspect the repo).

---

## 6. Competitors, similar tools, gap

Mobile (iTunes lookups from the concept doc, dated 2026-10-05, not re-opened: Malwarebytes 110,459 ratings https://itunes.apple.com/lookup?id=1327105431&country=us ; Hash Calculator 119 https://itunes.apple.com/lookup?id=655753093&country=us ; Extended File Info 31 https://itunes.apple.com/lookup?id=1606340771&country=us).
New this session (iTunes search, US, 2026-11-03): file inspector/hex viewer apps are tiny - HEX Editor 24 ratings $2.99, Hexer 26 ratings $3.99, PotoHEX 17 ratings free, File Viewer 5 ratings, Browser & File Manager 298 ratings. https://itunes.apple.com/search?term=file+inspector+hex+viewer+magic+bytes&entity=software&country=us&limit=8 . A first search ("file type checker virus scan") returned only document scanners (camera apps), i.e. no direct competitor surfaced in the iOS store results I saw. This is not proof of absence; the Play Store was not searched (no tool access): UNVERIFIED.
Android: F-Droid "Magic" file-type guesser, last updated 2020 (listing seen in search results only) https://apt.izzysoft.de/fdroid/index/apk/com.hzy.magic.app . Flutter `file_magic_number` is a library, not an app.
Desktop/open source:
- oletools / olevba (VBA detection, AutoExec/Suspicious keywords, IOC extraction) https://raw.githubusercontent.com/decalage2/oletools/master/oletools/olevba.py
- pdfid / pdf-parser https://blog.didierstevens.com/programs/pdf-tools/
- Detect It Easy (MIT) https://github.com/horsicq/Detect-It-Easy
- VirusTotal, MalwareBazaar (section 3).
Gap (DESIGN conclusion): no mobile app found that combines offline true-type detection + container/macro/PDF-action checks + per-finding evidence ("bytes 0..3 = 50 4B 03 04"), with no upload. Value is educational transparency, not detection coverage. Product viability stays weak (VT free, big AVs), as the concept's own 4/10; as a course project it is strong.

---

## 7. Recommended architecture

### 7.1 Layers (DESIGN)
```
lib/
  core/        # pure Dart, no Flutter imports, unit-testable with sample files
    sniff/     # SignatureTable, Sniffer (reads first 64 KB + selected offsets via RandomAccess)
    parsers/   # ZipCd (central directory), Cfb (OLE2), PdfScan, Axml, Lnk, TextSniff
    rules/     # one class per rule: Rule { id, applies(FileInfo), run(ctx) -> List<Finding> }
    engine.dart# runs rules under budgets (time, bytes), aggregates
    model/     # Finding, ScanResult, Evidence
  data/        # history (sqflite or drift), settings (shared_preferences), secure storage (BYO keys)
  platform/    # file_picker + receive_sharing_intent adapters, copy-to-cache, delete-after-scan
  ui/          # screens (section 8), riverpod providers
```
Keep `core/` Flutter-free so the whole rule set can run in a Dart CLI over `demo-samples/` for the teacher/report (same engine, two front ends). Run scanning in an `Isolate` (`compute`) so huge files do not freeze the UI.

### 7.2 Result model
```
ScanResult { id, fileName (display, with control chars made visible), size, scannedAt,
             declaredType (from extension), detectedType (id + label + confidence),
             hashes{sha256,sha1,md5}, risk: ok|caution|danger, findings[] , limits[] }
Finding   { ruleId, severity(info|low|medium|high), title, whyText (plain language, i18n key),
            evidence[] , learnMoreKey }
Evidence  { kind: bytes|entryName|keyword|offset|string, offset, length, hexPreview, text }
```
Risk = max severity of findings with explicit mapping (e.g. any High => danger; any Medium => caution; none => "no red flags found"). `limits[]` lists what could not be checked (encrypted entries skipped, file > cap, nested depth hit) and is shown on the result screen so partial scans never look complete. Rules are pure and deterministic: same bytes => same result; add a golden-file test per rule (only if the project falls under a tests policy; otherwise verify with the demo-sample CLI).

### 7.3 Privacy (KVKK / store forms)
- Nothing uploaded; no analytics/ads SDKs; no network permission needed in v1 (INTERNET permission only if BYO-key lookup is built; consider shipping v1 without it and opening the VT link with `url_launcher`, which needs no INTERNET permission in our app).
- Stored: history rows (file name, size, hashes, verdict, time). File contents are never persisted; shared copies in cache are deleted right after the scan and on app start. Provide "clear history" and "delete all data".
- Apple: data processed only on device is not "collected" and needs no disclosure; "collect" = transmitting off-device in a form accessible longer than needed to service the request. https://developer.apple.com/app-store/app-privacy-details/ . Google Play: "collect" = transmitting data off the device; on-device-only processing needs no disclosure; a privacy policy link is still required even for apps collecting nothing; declare whether users can request deletion. https://support.google.com/googleplay/android-developer/answer/10787469 . The Play page does not state specific account-deletion rules (UNVERIFIED; if there are no accounts, there is nothing to delete beyond local data).
- KVKK specifics (legal text) not researched here: UNVERIFIED. With no data leaving the device and no account, the processing is local to the user's own device; still publish a Turkish privacy notice (aydınlatma metni) stating this.
- Drop the concept's "login with Apple/Google" and "cloud backup": for this app a login is not needed and contradicts the privacy story. (If a Plus tier is kept, subscription management screens come back; for the course project, remove monetisation.)

---

## 8. Screens

Core flow
1. Splash/launch (brand only).
2. Onboarding (3 steps, Skip): what it does / "never opens or uploads your file" / how to send a file (share sheet or picker). Final step: single "Start" button. No permission requests.
3. Home: big "Choose file" button, "or share a file to DosyaRöntgen" hint, last 5 results, link to Samples/Learn.
4. Scanning (progress, cancel button, which step is running; shows file name and size).
5. Result summary: risk banner (Red flags / Be careful / No red flags found), "Name says X - content is Y" side by side, top 3 reasons, hashes shortcut, "What should I do?" (do not open / delete / verify with sender), the standing "not an antivirus" line.
6. Evidence detail (one screen with sections per finding): hex preview of header bytes with highlighted range and offset; type-mismatch explanation.
7. Archive contents: entry list with flags (`../`, absolute, symlink, executable, encrypted, double extension), compression ratio, nested depth.
8. Document findings (Office/PDF): macro stream present, external template URL, PDF keywords with counts and first offsets, embedded files list.
9. APK findings: package name, version, permission list with "dangerous" highlighted, stray DEX/native libs.
10. Fingerprint: SHA-256/SHA-1/MD5 with copy buttons, "Look up on VirusTotal (opens browser; only the hash is used)" + privacy note; optional "Check with my API key" if built.
11. History (list, swipe to delete, empty state) and history item = reopen result (no file needed).
12. Samples / Learn: "Try with harmless samples" (bundled demo files, EICAR) and short lessons ("Why extensions lie", "Zip Slip", "Macros"). Useful for the class demo and for store reviewers.
13. Error / empty / offline states: unreadable file, file too large (cap exceeded), permission/URI expired, password-protected archive, unsupported type ("we looked at the header only"). (App needs no internet, so offline is a non-error; only the VT link needs it.)

Store-mandatory / support
14. Settings: language (TR/EN), scan limits (max size), "delete shared copies after scan" (always on, shown), history on/off, clear history, BYO VT key (if built), theme.
15. Privacy policy (in-app web view or text + public URL, also entered in both store consoles).
16. About / licenses (version, open source licences via Flutter `showLicensePage`, credits for signature sources, contact/support email, "not an antivirus" disclaimer).
17. Data deletion: "Delete all local data" with confirmation (history + settings + keys); state that no server data exists. If no accounts exist this replaces account deletion.
18. Terms of use (short) + support/contact.
Conditional: paywall/subscription screens only if monetisation survives (not for the course project).

---

## 9. Open risks and UNVERIFIED list
- VT ToS clauses on embedding keys, proxying and attribution not read (page returned title only).
- Apple Info.plist keys (`CFBundleDocumentTypes`, `LSSupportsOpeningDocumentsInPlace`), iOS file picker behaviour of `file_picker` for arbitrary files: unverified on official pages.
- AXML START_ELEMENT code 0x0102, ZIP symlink mode bits, `Macros`/`_VBA_PROJECT_CUR` OLE stream names, exact OPC `attachedTemplate` URI: unverified here (implementation must be checked against AOSP `ResourceTypes.h`, Info-ZIP, MS-OVBA, ECMA-376).
- olevba AutoExec/Suspicious keyword lists not read.
- Play Store competitor search not done; iOS competitor search was shallow (two queries).
- False positives: legitimate zips with `../`, JARs/APKs with executables and `.dex` are normal. Rules need an "expected for this type" allow-list per container (APK may contain `classes.dex`; docx must not).
- False negatives: obfuscated PDFs (compressed ObjStm), password-protected archives, Excel 4.0 macros, polyglot files, zero-day malware. Wording must never promise safety.
- Time: own CD parser + CFB reader + AXML parser + PDF scanner is the real effort; the concept's 8 days is tight for 3 people if all are included. Suggested cut for the course: signature table, ZIP/OOXML/APK(name+permissions), PDF keywords, filename tricks, hashes; OLE macro detection by directory-name scan only.

## Sources opened (all fetched 2026-11-03)
https://docs.virustotal.com/reference/public-vs-premium-api · https://docs.virustotal.com/reference/file-info · https://docs.virustotal.com/docs/terms-of-service (title only) · https://bazaar.abuse.ch/api/ · https://raw.githubusercontent.com/decalage2/oletools/master/oletools/olevba.py (partial, 200k of 237k chars) · https://pub.dev/packages/mime · https://pub.dev/packages/file_magic_number · https://pub.dev/packages/file_picker · https://pub.dev/packages/receive_sharing_intent · https://pub.dev/packages/share_handler · https://pub.dev/packages/archive · https://en.wikipedia.org/wiki/List_of_file_signatures · https://www.eicar.org/download-anti-malware-testfile/ · https://security.snyk.io/research/zip-slip-vulnerability · https://blog.didierstevens.com/programs/pdf-tools/ (first 100k chars) · https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-shllink/c3376b21-0931-45e4-b2fc-a48ac0e60d15 · https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-shllink/c41e062d-f764-4f13-bd4f-ea812ab9a4d1 · https://attack.mitre.org/techniques/T1221/ · T1553/005 · T1036/002 · T1027/006 · https://developer.android.com/training/data-storage/shared/documents-files · https://developer.android.com/training/sharing/receive · https://developer.android.com/guide/topics/manifest/manifest-intro · https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT (first 100k chars) · https://en.wikipedia.org/wiki/Zip_bomb · https://learn.microsoft.com/en-us/microsoft-365-apps/security/internet-macros-blocked · https://learn.microsoft.com/en-us/openspecs/office_file_formats/ms-offcrypto/3c34d72a-1a61-4b52-a893-196f9157f083 · https://developer.apple.com/app-store/app-privacy-details/ · https://support.google.com/googleplay/android-developer/answer/10787469 · https://github.com/horsicq/Detect-It-Easy · iTunes search endpoints (section 6) · web search result pages for AXML and file-type apps.
