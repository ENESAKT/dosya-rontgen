/// Orchestrates every check. Static analysis only: the file is never opened,
/// rendered, executed or extracted, and nothing leaves the device.
library;

import 'dart:convert';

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

const _dangerousTypes = {
  'pe',
  'elf',
  'macho',
  'dex',
  'apk',
  'lnk',
  'jar',
  'class',
};

String _categoryOf(String id) {
  switch (id) {
    case 'png' || 'jpeg' || 'gif' || 'webp' || 'svg':
      return 'image';
    case 'pdf' || 'ooxml' || 'ole2' || 'rtf':
      return 'document';
    case 'zip' || 'rar' || '7z' || 'gzip' || 'bzip2' || 'tar':
      return 'archive';
    case 'text' || 'html' || 'script':
      return 'text';
    case 'mp3' || 'mp4':
      return 'media';
    default:
      return id;
  }
}

/// Analyses [src]. [displayName] is the name as the sender app reports it (it may contain tricks).
AnalysisReport analyze(
  FileSource src, {
  required String displayName,
  bool withHashes = true,
}) {
  final findings = <Finding>[];
  final ext = extOf(
    displayName.replaceAll(
      RegExp(r'[\u202A-\u202E\u2066-\u2069\u200B-\u200F\uFEFF]'),
      '',
    ),
  );
  findings.addAll(filenameFindings(displayName));

  final match = detectType(src);
  var typeId = match.id;
  var label = match.labelTr;
  ApkManifestInfo? apkInfo;

  // EICAR is a standard antivirus test string: report it loudly and honestly.
  final head = src.read(0, 128);
  if (utf8
      .decode(head, allowMalformed: true)
      .contains(
        r'X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*',
      )) {
    findings.add(
      const Finding(
        id: 'eicar',
        severity: Severity.high,
        titleTr: 'EICAR test dizesi',
        reasonTr: 'Bu, antivirüs yazılımlarını denemek için kullanılan standart bir test dosyasıdır; zararlı değildir ama tarayıcılar bunu virüs olarak işaretler.',
        evidence: Evidence(offset: 0),
      ),
    );
  }

  switch (typeId) {
    case 'zip':
      final zl = parseZip(src);
      if (zl == null) {
        findings.add(
          const Finding(
            id: 'zip.unreadable',
            severity: Severity.low,
            titleTr: 'Arşiv dizini okunamadı',
            reasonTr: 'ZIP imzası var ama merkezi dizin bozuk ya da eksik; kasıtlı bozulmuş olabilir.',
            evidence: Evidence(offset: 0),
          ),
        );
        break;
      }
      final manifest = zl.find('AndroidManifest.xml');
      final isApk =
          manifest != null &&
          zl.entries.any((e) => RegExp(r'^classes\d*\.dex$').hasMatch(e.name));
      final ooxml = analyzeOoxml(src, zl);
      var container = 'zip';
      if (isApk) {
        container = 'apk';
        typeId = 'apk';
        label = 'Android uygulaması (APK)';
        final raw = readMemberHead(src, manifest, cap: 2 * 1024 * 1024);
        apkInfo = parseAxml(raw);
        findings.addAll(apkFindings(apkInfo, manifestPath: manifest.name));
      } else if (ooxml.isOoxml) {
        container = 'ooxml';
        typeId = 'ooxml';
        final kindTr = switch (ooxml.kind) {
          'word' => 'Word',
          'excel' => 'Excel',
          'powerpoint' => 'PowerPoint',
          _ => 'Office',
        };
        label =
            '$kindTr belgesi (OOXML${ooxml.macroEnabledType ? ', makro etkin' : ''})';
        findings.addAll(ooxml.findings);
        if (ooxml.macroEnabledType &&
            const {
              'docx',
              'xlsx',
              'pptx',
              'dotx',
              'xltx',
              'potx',
            }.contains(ext)) {
          findings.add(
            Finding(
              id: 'ooxml.macro_ext_mismatch',
              severity: Severity.high,
              titleTr: 'Makrosuz uzantı, makrolu belge',
              reasonTr:
                  'Dosya ".$ext" adını taşıyor ama içeriği makro etkin bir Office belgesi.',
              evidence: const Evidence(entryPath: '[Content_Types].xml'),
            ),
          );
        }
      } else if (zl.has('META-INF/MANIFEST.MF')) {
        container = 'jar';
        typeId = 'jar';
        label = 'Java arşivi (JAR)';
      } else if (zl.entries.any(
        (e) => RegExp(r'^Payload/[^/]+\.app/').hasMatch(e.name),
      )) {
        container = 'ipa';
        typeId = 'ipa';
        label = 'iOS uygulaması (IPA)';
      }
      findings.addAll(zipFindings(src, zl, container: container));
    case 'ole2':
      findings.addAll(ole2Findings(src, parseOle2(src)));
    case 'pdf':
      findings.addAll(pdfFindings(src));
    case 'html' || 'svg':
      findings.addAll(htmlFindings(src, isSvg: typeId == 'svg'));
    case 'iso':
      findings.add(
        Finding(
          id: 'iso.disk_image',
          severity: Severity.medium,
          titleTr: 'Disk görüntüsü',
          reasonTr: 'ISO/IMG dosyaları içindeki dosyaların indirme işaretini (MOTW) taşımamasına yol açabilir; saldırganlar bu yüzden kullanır.',
          evidence: Evidence(offset: match.offset, bytesHex: match.bytesHex),
        ),
      );
  }

  // Executable content is worth a notice even when the name is honest: files are usually forwarded to PCs.
  if (_dangerousTypes.contains(typeId) && typeId != 'class') {
    findings.add(
      Finding(
        id: 'file.executable',
        severity: Severity.medium,
        titleTr: 'Çalıştırılabilir program',
        reasonTr:
            '${label.split(' (').first} türünde. Telefonda çalışmasa bile bilgisayara iletildiğinde kod çalıştırabilir.',
        evidence: Evidence(offset: match.offset, bytesHex: match.bytesHex),
      ),
    );
  }

  // Extension versus real content.
  final allowed = extensionToTypes[ext];
  if (allowed != null &&
      typeId != 'unknown' &&
      typeId != 'empty' &&
      !allowed.contains(typeId)) {
    final textLike = typeId == 'text' && allowed.contains('script');
    final sameCategory =
        _categoryOf(typeId) ==
        allowed.map(_categoryOf).firstWhere((_) => true, orElse: () => '');
    final dangerous = _dangerousTypes.contains(typeId);
    // A plain .zip holding an OOXML/JAR/APK is still a ZIP container: do not shout.
    final zipFlavour =
        allowed.contains('zip') &&
        const {'ooxml', 'jar', 'apk', 'ipa'}.contains(typeId);
    if (!textLike && !zipFlavour) {
      findings.add(
        Finding(
          id: 'type.mismatch',
          severity: dangerous
              ? Severity.high
              : (sameCategory ? Severity.low : Severity.medium),
          titleTr: 'Uzantı ile gerçek tür uyuşmuyor',
          reasonTr:
              'Ad ".$ext" diyor, ama dosyanın içeriği "$label". ${dangerous ? 'Çalıştırılabilir bir dosya masum bir uzantının arkasına saklanmış olabilir.' : 'Gönderen uzantıyı yanlış ya da kasıtlı değiştirmiş olabilir.'}',
          evidence: Evidence(offset: match.offset, bytesHex: match.bytesHex),
        ),
      );
    }
  }

  return AnalysisReport(
    displayName: displayName,
    claimedExtension: ext,
    realTypeId: typeId,
    realTypeLabelTr: label,
    verdict: Verdict(findings),
    hashes: withHashes ? computeHashes(src) : null,
    size: src.length,
    apk: apkInfo,
  );
}
