// CHECK 9: Office external links and objects
// Looks at:      Word, Excel and PowerPoint files: links to other places, objects stored inside.
// Function:      checkOfficeExternalLinks()
// Compares with: relationship types, remote address starts, ActiveX path, DDE word,
//                OLE magic bytes, OLE stream names (all at the bottom of this file)
// Caught when:   the document loads a template from the network, or carries an embedded object, ActiveX or DDE.
library;

import 'dart:typed_data';

import '../../engine/ole2.dart' show parseOle2;
import '../../engine/verdict.dart';
import '../../engine/zip_listing.dart';
import '../check.dart';

const Check officeExternalLinksCheck = Check(
  number: 9,
  titleTr: 'Office dış bağlantıları ve nesneleri',
  group: CheckGroup.documentContent,
  run: checkOfficeExternalLinks,
);

CheckResult checkOfficeExternalLinks(ScanContext ctx) {
  // Only Office files have these links and objects.
  if (ctx.realType != 'ooxml' && ctx.realType != 'ole2') {
    return notNeeded(
      officeExternalLinksCheck,
      'Dış bağlantı ve gömülü nesne yalnızca Word, Excel ve PowerPoint dosyalarında aranır. Bu dosya onlardan biri değil.',
    );
  }
  final findings = ctx.realType == 'ooxml'
      ? _newOfficeLinks(ctx)
      : _oldOfficeObjects(ctx);
  return fromFindings(
    officeExternalLinksCheck,
    findings,
    passedWhyTr:
        'Belge dışarıdan bir şey yüklemiyor, içinde gömülü nesne de yok.',
    foundTr: 'Belge dışarıdan içerik yüklüyor ya da içinde gömülü nesne var.',
    adviceTr: 'belgeyi açma, gönderene sor.',
  );
}

// New Office files (docx, xlsx, pptx): a ZIP, so we read its list of files.
List<Finding> _newOfficeLinks(ScanContext ctx) {
  final src = ctx.src;
  final zip = ctx.zip;
  final out = <Finding>[];
  if (zip == null) return out;

  // 1) Relationship files (*.rels): a target marked "External" that points to the network.
  final tagPattern = RegExp(r'<Relationship\b[^>]*>', caseSensitive: false);
  for (final e in zip.entries) {
    if (!e.name.toLowerCase().endsWith(relationshipFileEnd)) continue;
    final text = memberText(src, e, cap: 256 * 1024);
    for (final match in tagPattern.allMatches(text)) {
      final tag = match.group(0)!;
      if (_attribute(tag, 'TargetMode').toLowerCase() != externalMode) continue;
      final type = _attribute(tag, 'Type');
      final target = _attribute(tag, 'Target');
      if (!remoteTarget.hasMatch(target)) continue;
      if (type.endsWith(templateType)) {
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
      } else if (externalTypes.any(type.endsWith)) {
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

  // 2) Old-style OLE objects stored in an "embeddings" folder.
  var budget = totalInflateBudget;
  for (final e in zip.entries) {
    if (e.isDirectory || e.encrypted || budget <= 0) continue;
    final head = readMemberHead(src, e, cap: 8);
    budget -= head.length;
    if (!_startsWithOleMagic(head)) continue;
    if (!embeddingFolders.any((folder) => e.name.startsWith(folder))) continue;
    out.add(
      Finding(
        id: 'ooxml.embedded_ole',
        severity: Severity.medium,
        titleTr: 'Gömülü OLE nesnesi',
        reasonTr:
            '"${e.name}" belgeye gömülmüş eski biçimli bir nesne; içinde kod olabilir.',
        evidence: Evidence(
          entryPath: e.name,
          offset: e.localOffset,
          bytesHex: hexOf(head, 8),
        ),
      ),
    );
  }

  // 3) ActiveX controls.
  for (final e in zip.entries) {
    if (e.name.contains(activeXFolder) || e.name.startsWith('activeX/')) {
      out.add(
        Finding(
          id: 'ooxml.activex',
          severity: Severity.medium,
          titleTr: 'ActiveX denetimi içeriyor',
          reasonTr: 'ActiveX bileşenleri belge içinde kod çalıştırmak için kullanılabilir.',
          evidence: Evidence(entryPath: e.name, offset: e.localOffset),
        ),
      );
      break; // one finding is enough
    }
  }

  // 4) A DDE field runs a command without any macro.
  final doc = zip.find(wordDocumentPath);
  if (doc != null && memberText(src, doc).contains(ddeWord)) {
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

// Old Office files (doc, xls, ppt): look for an embedded object in the OLE2 folder tree.
List<Finding> _oldOfficeObjects(ScanContext ctx) {
  final entries = parseOle2(ctx.src);
  if (entries == null) return [];
  for (final e in entries) {
    final path = e.path.toLowerCase();
    if (path.startsWith(oleObjectPool) || path.contains(oleNativeStream)) {
      return [
        Finding(
          id: 'ole2.embedded_object',
          severity: Severity.medium,
          titleTr: 'Gömülü nesne var',
          reasonTr:
              'Belgeye başka bir dosya ya da nesne gömülmüş ("${e.path}"); içinde program olabilir.',
          evidence: Evidence(entryPath: e.path),
        ),
      ];
    }
  }
  return [];
}

// Reads one attribute of a tag: Target="http://..." -> http://...
String _attribute(String tag, String name) =>
    RegExp(
      '$name\\s*=\\s*"([^"]*)"',
      caseSensitive: false,
    ).firstMatch(tag)?.group(1) ??
    '';

bool _startsWithOleMagic(Uint8List head) {
  if (head.length < oleMagic.length) return false;
  for (var i = 0; i < oleMagic.length; i++) {
    if (head[i] != oleMagic[i]) return false;
  }
  return true;
}

// ---- Rules this check compares against ----

/// Relationship files end with this.
const relationshipFileEnd = '.rels';

/// A link is outside the file only when it is marked like this.
const externalMode = 'external';

/// Addresses that leave the computer: web, ftp, file, network share.
final remoteTarget = RegExp(
  r'^(https?:|ftp:|file:|\\\\|//)',
  caseSensitive: false,
);

/// A template loaded from outside (template injection).
const templateType = '/attachedTemplate';

/// Other relationship types that load something from outside.
const externalTypes = ['/oleObject', '/frame', '/externalLink', '/subDocument'];

/// Folders where Office keeps embedded objects.
const embeddingFolders = [
  'word/embeddings/',
  'xl/embeddings/',
  'ppt/embeddings/',
];

/// The first 8 bytes of every old Office (OLE2) file.
const oleMagic = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

/// ActiveX controls live in this folder.
const activeXFolder = '/activeX/';

/// The Word document part and the field word that runs a command.
const wordDocumentPath = 'word/document.xml';
const ddeWord = 'DDEAUTO';

/// Old Office: where embedded objects are kept (lower case).
const oleObjectPool = 'objectpool';
const oleNativeStream = 'ole10native';
