/// OOXML (docx/xlsx/pptx and macro-enabled variants) checks on top of the ZIP listing.
library;

import 'dart:typed_data';

import 'source.dart';
import 'verdict.dart';
import 'zip_listing.dart';

class OoxmlInfo {
  OoxmlInfo({
    required this.isOoxml,
    this.kind,
    required this.macroEnabledType,
    required this.findings,
  });

  final bool isOoxml;

  /// `word`, `excel`, `powerpoint` or null.
  final String? kind;

  /// `[Content_Types].xml` declares a macroEnabled main part (docm/xlsm/pptm).
  final bool macroEnabledType;
  final List<Finding> findings;
}

const _oleMagic = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

bool _hasOleMagic(Uint8List h) {
  if (h.length < 8) return false;
  for (var i = 0; i < 8; i++) {
    if (h[i] != _oleMagic[i]) return false;
  }
  return true;
}

bool looksLikeOoxml(ZipListing zl) =>
    zl.has('[Content_Types].xml') &&
    zl.entries.any(
      (e) =>
          e.name.startsWith('word/') ||
          e.name.startsWith('xl/') ||
          e.name.startsWith('ppt/'),
    );

OoxmlInfo analyzeOoxml(FileSource src, ZipListing zl) {
  final findings = <Finding>[];
  final isOoxml = looksLikeOoxml(zl);
  String? kind;
  if (zl.entries.any((e) => e.name.startsWith('word/'))) {
    kind = 'word';
  } else if (zl.entries.any((e) => e.name.startsWith('xl/'))) {
    kind = 'excel';
  } else if (zl.entries.any((e) => e.name.startsWith('ppt/'))) {
    kind = 'powerpoint';
  }
  if (!isOoxml) {
    return OoxmlInfo(
      isOoxml: false,
      macroEnabledType: false,
      findings: findings,
    );
  }

  // 1) Macro container by name.
  final macroNames = <String>{};
  for (final e in zl.entries) {
    if (e.name.toLowerCase().endsWith('vbaproject.bin')) {
      macroNames.add(e.name);
      findings.add(
        Finding(
          id: 'ooxml.vba_project',
          severity: Severity.high,
          titleTr: 'Belgede makro (VBA) var',
          reasonTr:
              '"${e.name}" bu belgenin makro kodu taşıdığını gösterir. Makrolar bilgisayarda program çalıştırabilir.',
          evidence: Evidence(entryPath: e.name, offset: e.localOffset),
        ),
      );
    }
  }

  // 2) OLE magic on any other member (renamed macro/OLE payloads), like olevba does.
  var budget = totalInflateBudget;
  for (final e in zl.entries) {
    if (macroNames.contains(e.name) ||
        e.isDirectory ||
        e.encrypted ||
        budget <= 0) {
      continue;
    }
    final head = readMemberHead(src, e, cap: 8);
    budget -= head.length;
    if (!_hasOleMagic(head)) continue;
    final embedded =
        e.name.startsWith('word/embeddings/') ||
        e.name.startsWith('xl/embeddings/') ||
        e.name.startsWith('ppt/embeddings/');
    findings.add(
      Finding(
        id: embedded ? 'ooxml.embedded_ole' : 'ooxml.hidden_ole',
        severity: embedded ? Severity.medium : Severity.high,
        titleTr: embedded
            ? 'Gömülü OLE nesnesi'
            : 'Gizlenmiş OLE içeriği (olası makro)',
        reasonTr: embedded
            ? '"${e.name}" belgeye gömülmüş eski biçimli bir nesne; içinde kod olabilir.'
            : '"${e.name}" adı masum ama baytları eski Office (OLE) imzası taşıyor; makro dosyaları bu şekilde saklanabilir.',
        evidence: Evidence(
          entryPath: e.name,
          offset: e.localOffset,
          bytesHex: hexOf(head, 8),
        ),
      ),
    );
  }

  // 3) Content types.
  var macroType = false;
  final ctEntry = zl.find('[Content_Types].xml');
  if (ctEntry != null) {
    final ct = memberText(src, ctEntry);
    if (ct.toLowerCase().contains('macroenabled')) macroType = true;
    if (ct.contains('application/vnd.ms-office.vbaProject') &&
        macroNames.isEmpty) {
      findings.add(
        Finding(
          id: 'ooxml.vba_content_type',
          severity: Severity.high,
          titleTr: 'Makro içerik türü bildirilmiş',
          reasonTr: 'Belge, VBA proje türünde bir parça bildiriyor.',
          evidence: Evidence(
            entryPath: ctEntry.name,
            offset: ctEntry.localOffset,
          ),
        ),
      );
    }
  }

  // 4) Relationships: remote template injection and other external targets.
  final relRe = RegExp(r'<Relationship\b[^>]*>', caseSensitive: false);
  String attr(String tag, String name) =>
      RegExp(
        '$name\\s*=\\s*"([^"]*)"',
        caseSensitive: false,
      ).firstMatch(tag)?.group(1) ??
      '';
  for (final e in zl.entries.where(
    (e) => e.name.toLowerCase().endsWith('.rels'),
  )) {
    for (final m in relRe.allMatches(memberText(src, e, cap: 256 * 1024))) {
      final tag = m.group(0)!;
      if (attr(tag, 'TargetMode').toLowerCase() != 'external') continue;
      final type = attr(tag, 'Type');
      final target = attr(tag, 'Target');
      final remote = RegExp(
        r'^(https?:|ftp:|file:|\\\\|//)',
        caseSensitive: false,
      ).hasMatch(target);
      if (type.endsWith('/attachedTemplate') && remote) {
        findings.add(
          Finding(
            id: 'ooxml.template_injection',
            severity: Severity.high,
            titleTr: 'Uzak şablon enjeksiyonu',
            reasonTr:
                'Belge açılırken "$target" adresinden bir şablon indirmeye ayarlı. Saldırganlar makroyu belgenin içine koymadan böyle yükler.',
            evidence: Evidence(entryPath: e.name, offset: e.localOffset),
          ),
        );
      } else if (remote &&
          (type.endsWith('/oleObject') ||
              type.endsWith('/frame') ||
              type.endsWith('/externalLink') ||
              type.endsWith('/subDocument'))) {
        findings.add(
          Finding(
            id: 'ooxml.external_target',
            severity: Severity.medium,
            titleTr: 'Dış kaynağa bağlantı',
            reasonTr:
                'Belge "$target" adresindeki bir kaynağı açılırken yüklemeye çalışır.',
            evidence: Evidence(entryPath: e.name, offset: e.localOffset),
          ),
        );
      }
    }
  }

  // 5) ActiveX and DDE.
  final activeX = zl.entries
      .where(
        (e) => e.name.contains('/activeX/') || e.name.startsWith('activeX/'),
      )
      .toList();
  if (activeX.isNotEmpty) {
    findings.add(
      Finding(
        id: 'ooxml.activex',
        severity: Severity.medium,
        titleTr: 'ActiveX denetimi içeriyor',
        reasonTr: 'ActiveX bileşenleri belge içinde kod çalıştırmak için kullanılabilir.',
        evidence: Evidence(
          entryPath: activeX.first.name,
          offset: activeX.first.localOffset,
        ),
      ),
    );
  }
  final doc = zl.find('word/document.xml');
  if (doc != null &&
      memberText(src, doc, cap: 512 * 1024).contains('DDEAUTO')) {
    findings.add(
      Finding(
        id: 'ooxml.dde',
        severity: Severity.medium,
        titleTr: 'DDE alanı (DDEAUTO)',
        reasonTr: 'DDE alanları makro olmadan komut çalıştırmak için kötüye kullanılır.',
        evidence: Evidence(entryPath: doc.name, offset: doc.localOffset),
      ),
    );
  }

  return OoxmlInfo(
    isOoxml: true,
    kind: kind,
    macroEnabledType: macroType,
    findings: findings,
  );
}
