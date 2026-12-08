/// Modern Office files (docx/xlsx/pptx and macro-enabled variants) are ZIP files.
/// These checks read only the entry list and a few small members of that ZIP.
library;

import 'dart:typed_data';

import 'source.dart';
import 'verdict.dart';
import 'zip_listing.dart';

/// Extensions that promise "no macros".
const _macroFreeExts = {'docx', 'xlsx', 'pptx', 'dotx', 'xltx', 'potx'};

const _oleMagic = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

bool _startsWithOleMagic(Uint8List head) {
  if (head.length < 8) return false;
  for (var i = 0; i < 8; i++) {
    if (head[i] != _oleMagic[i]) return false;
  }
  return true;
}

/// An Office ZIP has `[Content_Types].xml` and a `word/`, `xl/` or `ppt/` folder.
bool looksLikeOoxml(ZipListing zl) =>
    zl.has('[Content_Types].xml') &&
    zl.entries.any(
      (e) =>
          e.name.startsWith('word/') ||
          e.name.startsWith('xl/') ||
          e.name.startsWith('ppt/'),
    );

/// `Word`, `Excel`, `PowerPoint` or `Office` (Turkish UI names are the same).
String ooxmlKindName(ZipListing zl) {
  if (zl.entries.any((e) => e.name.startsWith('word/'))) return 'Word';
  if (zl.entries.any((e) => e.name.startsWith('xl/'))) return 'Excel';
  if (zl.entries.any((e) => e.name.startsWith('ppt/'))) return 'PowerPoint';
  return 'Office';
}

/// True when `[Content_Types].xml` declares a macro-enabled main part (docm/xlsm/pptm).
bool isMacroEnabledType(FileSource src, ZipListing zl) {
  final ct = zl.find('[Content_Types].xml');
  if (ct == null) return false;
  return memberText(src, ct).toLowerCase().contains('macroenabled');
}

/// Check 8: Office macros. Looks for the VBA container, an OLE file hiding under
/// another name, a VBA content type, and a macro-free extension on a macro document.
List<Finding> checkOfficeMacros(
  FileSource src,
  ZipListing zl, {
  required String ext,
}) {
  final out = <Finding>[];

  // 1) The macro container itself: vbaProject.bin.
  final macroNames = <String>{};
  for (final e in zl.entries) {
    if (!e.name.toLowerCase().endsWith('vbaproject.bin')) continue;
    macroNames.add(e.name);
    out.add(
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

  // 2) An old-style OLE file under an innocent name (outside `embeddings/`) may hide a macro.
  for (final e in _oleMembers(src, zl)) {
    if (macroNames.contains(e.entry.name) || _isEmbeddingPath(e.entry.name)) {
      continue;
    }
    out.add(
      Finding(
        id: 'ooxml.hidden_ole',
        severity: Severity.high,
        titleTr: 'Gizlenmiş OLE içeriği (olası makro)',
        reasonTr:
            '"${e.entry.name}" adı masum ama baytları eski Office (OLE) imzası taşıyor; makro dosyaları bu şekilde saklanabilir.',
        evidence: Evidence(
          entryPath: e.entry.name,
          offset: e.entry.localOffset,
          bytesHex: hexOf(e.head, 8),
        ),
      ),
    );
  }

  // 3) [Content_Types].xml announces a VBA part although no vbaProject.bin was found.
  final ct = zl.find('[Content_Types].xml');
  if (ct != null &&
      macroNames.isEmpty &&
      memberText(src, ct).contains('application/vnd.ms-office.vbaProject')) {
    out.add(
      Finding(
        id: 'ooxml.vba_content_type',
        severity: Severity.high,
        titleTr: 'Makro içerik türü bildirilmiş',
        reasonTr: 'Belge, VBA proje türünde bir parça bildiriyor.',
        evidence: Evidence(entryPath: ct.name, offset: ct.localOffset),
      ),
    );
  }

  // 4) Name says "no macros" (.docx) but the content is macro-enabled.
  if (isMacroEnabledType(src, zl) && _macroFreeExts.contains(ext)) {
    out.add(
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
  return out;
}

/// Check 9: external links and embedded objects: remote template, other remote
/// targets, embedded OLE objects, ActiveX and DDE fields.
List<Finding> checkOfficeExternalContent(FileSource src, ZipListing zl) {
  final out = <Finding>[];

  // 1) Relationship files (*.rels): targets marked "External" that point to the network.
  final relationship = RegExp(r'<Relationship\b[^>]*>', caseSensitive: false);
  String attr(String tag, String name) =>
      RegExp(
        '$name\\s*=\\s*"([^"]*)"',
        caseSensitive: false,
      ).firstMatch(tag)?.group(1) ??
      '';
  final relsFiles = zl.entries.where(
    (e) => e.name.toLowerCase().endsWith('.rels'),
  );
  for (final e in relsFiles) {
    for (final m in relationship.allMatches(
      memberText(src, e, cap: 256 * 1024),
    )) {
      final tag = m.group(0)!;
      if (attr(tag, 'TargetMode').toLowerCase() != 'external') continue;
      final type = attr(tag, 'Type');
      final target = attr(tag, 'Target');
      final remote = RegExp(
        r'^(https?:|ftp:|file:|\\\\|//)',
        caseSensitive: false,
      ).hasMatch(target);
      if (!remote) continue;
      if (type.endsWith('/attachedTemplate')) {
        out.add(
          Finding(
            id: 'ooxml.template_injection',
            severity: Severity.high,
            titleTr: 'Uzak şablon enjeksiyonu',
            reasonTr:
                'Belge açılırken "$target" adresinden bir şablon indirmeye ayarlı. Saldırganlar makroyu belgenin içine koymadan böyle yükler.',
            evidence: Evidence(entryPath: e.name, offset: e.localOffset),
          ),
        );
      } else if (type.endsWith('/oleObject') ||
          type.endsWith('/frame') ||
          type.endsWith('/externalLink') ||
          type.endsWith('/subDocument')) {
        out.add(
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

  // 2) OLE objects stored in the `embeddings/` folder.
  for (final e in _oleMembers(src, zl)) {
    if (!_isEmbeddingPath(e.entry.name)) continue;
    out.add(
      Finding(
        id: 'ooxml.embedded_ole',
        severity: Severity.medium,
        titleTr: 'Gömülü OLE nesnesi',
        reasonTr:
            '"${e.entry.name}" belgeye gömülmüş eski biçimli bir nesne; içinde kod olabilir.',
        evidence: Evidence(
          entryPath: e.entry.name,
          offset: e.entry.localOffset,
          bytesHex: hexOf(e.head, 8),
        ),
      ),
    );
  }

  // 3) ActiveX controls.
  final activeX = zl.entries
      .where(
        (e) => e.name.contains('/activeX/') || e.name.startsWith('activeX/'),
      )
      .toList();
  if (activeX.isNotEmpty) {
    out.add(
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

  // 4) DDE field (runs a command without a macro).
  final doc = zl.find('word/document.xml');
  if (doc != null && memberText(src, doc).contains('DDEAUTO')) {
    out.add(
      Finding(
        id: 'ooxml.dde',
        severity: Severity.medium,
        titleTr: 'DDE alanı (DDEAUTO)',
        reasonTr:
            'DDE alanları makro olmadan komut çalıştırmak için kullanılır.',
        evidence: Evidence(entryPath: doc.name, offset: doc.localOffset),
      ),
    );
  }
  return out;
}

bool _isEmbeddingPath(String name) =>
    name.startsWith('word/embeddings/') ||
    name.startsWith('xl/embeddings/') ||
    name.startsWith('ppt/embeddings/');

/// Members of the ZIP whose first 8 bytes are the OLE signature, whatever their name.
/// Reads at most 8 bytes per member and stops at a total budget.
List<({ZipEntry entry, Uint8List head})> _oleMembers(
  FileSource src,
  ZipListing zl,
) {
  final found = <({ZipEntry entry, Uint8List head})>[];
  var budget = totalInflateBudget;
  for (final e in zl.entries) {
    if (e.isDirectory || e.encrypted || budget <= 0) continue;
    final head = readMemberHead(src, e, cap: 8);
    budget -= head.length;
    if (_startsWithOleMagic(head)) found.add((entry: e, head: head));
  }
  return found;
}
