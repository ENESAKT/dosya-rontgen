# Simplification decisions (12 checks)

Rule: an id stays when the course MD (section 5) treats it as part of one of the 12 checks.

| Check | Ids kept | Source file |
|---|---|---|
| 1 extension vs content | type.mismatch, file.executable | analyzer.dart |
| 2 double extension | name.double_ext, zip.double_ext | filename_tricks.dart, zip_checks.dart |
| 3 invisible name chars | name.bidi, name.zero_width, name.padding | filename_tricks.dart |
| 4 ZIP/APK/Office | (type decision) | analyzer.dart `_classifyZip` |
| 5 APK permissions | apk.permission_combo, apk.risky_permission, apk.manifest_unreadable | apk_manifest.dart |
| 6 ZIP bomb | zip.bomb | zip_checks.dart |
| 7 Zip Slip | zip.slip | zip_checks.dart |
| 8 Office macros | ooxml.vba_project, ooxml.hidden_ole, ooxml.vba_content_type, ooxml.macro_ext_mismatch, ole2.vba, ole2.macro_storage | ooxml.dart, ole2.dart |
| 9 external links/objects | ooxml.template_injection, ooxml.external_target, ooxml.embedded_ole, ooxml.activex, ooxml.dde, ole2.embedded_object | ooxml.dart, ole2.dart |
| 10 PDF | pdf.javascript, pdf.auto_action, pdf.launch, pdf.embedded_file, pdf.obfuscated_name, pdf.uri | pdf_scan.dart |
| 11 HTML/SVG | html.smuggling, html.blob_download, html.data_uri, html.iframe, html.meta_refresh, html.obfuscation, svg.script | html_scan.dart |
| 12 SHA-256 | hashes | hashes.dart |

## Cut

| Id / feature | Reason |
|---|---|
| zip.encrypted (+ "encrypted archive" error screen, allEncrypted) | not in the 12 |
| zip.symlink, zip.overlap, zip.long_name, zip.many_entries, zip.nested_exec, zip.unreadable, apk.hidden_code | extra ZIP rules, not in the 12 |
| pdf.objstm, pdf.encrypted | info only, hidden in UI |
| iso.disk_image, eicar | not in the 12 |
| signatures: rar, 7z, gzip, bzip2, tar, elf, mach-o, class, dex, iso, rtf, sqlite, lnk, mp3, mp4, jar, ipa, script | no check needs them (now "unknown" or plain ZIP) |
| demo assets kurulum.iso, sifreli.zip, ekler.zip | exercised only cut ids |
