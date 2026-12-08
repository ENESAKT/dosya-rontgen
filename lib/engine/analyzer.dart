/// Runs the 12 checks in order. Static analysis only: the file is never opened,
/// rendered, executed or extracted, and nothing leaves the device.
///
///  1 extension vs content      (type.mismatch, file.executable)  here
///  2 double extension          (name.double_ext, zip.double_ext)  filename_tricks / zip_checks
///  3 invisible name characters (name.bidi, name.zero_width, name.padding)  filename_tricks
///  4 ZIP / APK / Office        (decided here, see _classifyZip)
///  5 APK permissions           (apk.*)  apk_manifest
///  6 ZIP bomb                  (zip.bomb)  zip_checks
///  7 Zip Slip                  (zip.slip)  zip_checks
///  8 Office macros             (ooxml.*, ole2.*)  ooxml / ole2
///  9 Office external content   (ooxml.*, ole2.*)  ooxml / ole2
/// 10 PDF JavaScript / actions  (pdf.*)  pdf_scan
/// 11 HTML / SVG active content (html.*, svg.script)  html_scan
/// 12 SHA-256 fingerprint       (hashes)  hashes
library;

import 'apk_manifest.dart';
import 'filename_tricks.dart';
import 'hashes.dart';
import 'html_scan.dart';
import 'ole2.dart';
import 'ooxml.dart';
import 'pdf_scan.dart';
import 'signatures.dart';
import 'source.dart';
import 'verdict.dart';
import 'zip_checks.dart';
import 'zip_listing.dart';

class AnalysisReport {
  AnalysisReport({
    required this.displayName,
    required this.claimedExtension,
    required this.realTypeId,
    required this.realTypeLabelTr,
    required this.verdict,
    required this.hashes,
    required this.size,
    this.apk,
  });

  final String displayName;
  final String claimedExtension;
  final String realTypeId;
  final String realTypeLabelTr;
  final Verdict verdict;
  final Hashes? hashes;
  final int size;
  final ApkManifestInfo? apk;

  List<Finding> get findings => verdict.findings;
}

/// Analyses [src]. [displayName] is the name as the sender app reports it (it may contain tricks).
AnalysisReport analyze(
  FileSource src, {
  required String displayName,
  bool withHashes = true,
}) {
  final findings = <Finding>[];

  // Extension without the invisible characters, so the tricks cannot fool the comparison.
  final ext = extOf(
    displayName.replaceAll(
      RegExp(r'[\u202A-\u202E\u2066-\u2069\u200B-\u200F\uFEFF]'),
      '',
    ),
  );

  // Checks 2 and 3: the name itself.
  findings.addAll(checkDoubleExtension(displayName));
  findings.addAll(checkInvisibleNameChars(displayName));

  // The real type, from the first bytes.
  final match = detectType(src);
  var typeId = match.id;
  var label = match.labelTr;
  ApkManifestInfo? apkInfo;

  switch (typeId) {
    case 'zip':
      final zl = parseZip(src);
      if (zl == null) break; // ZIP signature but unreadable directory.
      // Check 4: is this ZIP an APK, an Office file or a plain archive?
      typeId = _classifyZip(src, zl);
      switch (typeId) {
        case 'apk':
          label = 'Android uygulaması (APK)';
          final manifest = zl.find('AndroidManifest.xml')!;
          apkInfo = parseAxml(
            readMemberHead(src, manifest, cap: 2 * 1024 * 1024),
          );
          findings.addAll(
            checkApkPermissions(apkInfo, manifestPath: manifest.name),
          ); // 5
        case 'ooxml':
          final macro = isMacroEnabledType(src, zl);
          label =
              '${ooxmlKindName(zl)} belgesi (OOXML${macro ? ', makro etkin' : ''})';
          findings.addAll(checkOfficeMacros(src, zl, ext: ext)); // 8
          findings.addAll(checkOfficeExternalContent(src, zl)); // 9
      }
      findings.addAll(checkZipEntryDoubleExtension(zl)); // 2
      findings.addAll(checkZipBomb(zl)); // 6
      findings.addAll(checkZipSlip(zl)); // 7
    case 'ole2':
      final entries = parseOle2(src);
      findings.addAll(checkOle2(entries)); // 8 and 9
    case 'pdf':
      findings.addAll(checkPdf(src)); // 10
    case 'html' || 'svg':
      findings.addAll(checkHtml(src, isSvg: typeId == 'svg')); // 11
  }

  // Check 1: extension versus real type.
  findings.addAll(checkFileExecutable(typeId, label, match));
  findings.addAll(checkExtensionMismatch(ext, typeId, label, match));

  return AnalysisReport(
    displayName: displayName,
    claimedExtension: ext,
    realTypeId: typeId,
    realTypeLabelTr: label,
    verdict: Verdict(findings),
    // Check 12: SHA-256 (with MD5 and SHA-1) fingerprint.
    hashes: withHashes ? computeHashes(src) : null,
    size: src.length,
    apk: apkInfo,
  );
}

/// Check 4: a ZIP is an APK when it has AndroidManifest.xml AND a classes.dex;
/// an Office file when it has the Office layout; otherwise a plain ZIP.
String _classifyZip(FileSource src, ZipListing zl) {
  final hasManifest = zl.has('AndroidManifest.xml');
  final hasDex = zl.entries.any(
    (e) => RegExp(r'^classes\d*\.dex$').hasMatch(e.name),
  );
  if (hasManifest && hasDex) return 'apk';
  if (looksLikeOoxml(zl)) return 'ooxml';
  return 'zip';
}

/// Programs are worth a notice even when the name is honest: files are often forwarded to PCs.
List<Finding> checkFileExecutable(
  String typeId,
  String label,
  TypeMatch match,
) {
  if (!dangerousTypes.contains(typeId)) return [];
  return [
    Finding(
      id: 'file.executable',
      severity: Severity.medium,
      titleTr: 'Çalıştırılabilir program',
      reasonTr:
          '${label.split(' (').first} türünde. Telefonda çalışmasa bile bilgisayara iletildiğinde kod çalıştırabilir.',
      evidence: Evidence(offset: match.offset, bytesHex: match.bytesHex),
    ),
  ];
}

/// Check 1: the extension says one thing, the content another.
/// high = a program hides behind a harmless name, low = same group (PNG named .jpg), else medium.
List<Finding> checkExtensionMismatch(
  String ext,
  String typeId,
  String label,
  TypeMatch match,
) {
  final allowed = extensionToTypes[ext];
  if (allowed == null || typeId == 'unknown' || typeId == 'empty') return [];
  if (allowed.contains(typeId)) return [];
  // A plain .zip that holds an Office file or an APK is still a ZIP: do not shout.
  if (allowed.contains('zip') && (typeId == 'ooxml' || typeId == 'apk')) {
    return [];
  }
  final dangerous = dangerousTypes.contains(typeId);
  final sameGroup = _groupOf(typeId) == _groupOf(allowed.first);
  return [
    Finding(
      id: 'type.mismatch',
      severity: dangerous
          ? Severity.high
          : (sameGroup ? Severity.low : Severity.medium),
      titleTr: 'Uzantı ile gerçek tür uyuşmuyor',
      reasonTr:
          'Ad ".$ext" diyor, ama dosyanın içeriği "$label". ${dangerous ? 'Çalıştırılabilir bir dosya masum bir uzantının arkasına saklanmış olabilir.' : 'Gönderen uzantıyı yanlış ya da kasıtlı değiştirmiş olabilir.'}',
      evidence: Evidence(offset: match.offset, bytesHex: match.bytesHex),
    ),
  ];
}

/// Types in the same group are only a small mistake (PNG vs JPEG).
String _groupOf(String typeId) => switch (typeId) {
  'png' || 'jpeg' || 'gif' || 'svg' => 'image',
  'pdf' || 'ooxml' || 'ole2' => 'document',
  'text' || 'html' => 'text',
  _ => typeId,
};
