// CHECK 8: Office macros
// Looks at:      Word, Excel and PowerPoint files: new ones (ZIP inside) and old ones (OLE2).
// Function:      checkOfficeMacros()
// Compares with: vbaProject.bin name, VBA content type, OLE magic bytes, macro-free extensions,
//                old-style macro folders (all at the bottom of this file)
// Caught when:   the document carries macro code, or hides it, or its name lies about it.
library;

import 'dart:typed_data';

import '../../engine/ole2.dart' show OleEntry, parseOle2;
import '../../engine/verdict.dart';
import '../../engine/zip_listing.dart';
import '../check.dart';

const Check officeMacrosCheck = Check(
  number: 8,
  titleTr: 'Office makroları',
  group: CheckGroup.documentContent,
  run: checkOfficeMacros,
);

CheckResult checkOfficeMacros(ScanContext ctx) {
  // Only Office files can have macros.
  if (ctx.realType != 'ooxml' && ctx.realType != 'ole2') {
    return notNeeded(
      officeMacrosCheck,
      'Makro yalnızca Word, Excel ve PowerPoint dosyalarında olur. Bu dosya onlardan biri değil.',
    );
  }
  final findings = ctx.realType == 'ooxml'
      ? _newOfficeMacros(ctx)
      : _oldOfficeMacros(ctx);
  return fromFindings(
    officeMacrosCheck,
    findings,
    passedWhyTr: 'Belgenin içinde makro kodu (vbaProject.bin) yok.',
    foundTr: 'Belgede makro (program kodu) izi var.',
    adviceTr: 'makroları etkinleştirme, belgeyi gönderene sor.',
  );
}

// New Office files (docx, xlsx, pptx): a ZIP, so we read its list of files.
List<Finding> _newOfficeMacros(ScanContext ctx) {
  final src = ctx.src;
  final zip = ctx.zip;
  final out = <Finding>[];
  if (zip == null) return out;

  // 1) The macro container itself: vbaProject.bin.
  final macroNames = <String>{};
  for (final e in zip.entries) {
    if (!e.name.toLowerCase().endsWith(vbaProjectName)) continue;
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

  // 2) A file that starts with the old OLE bytes but has an innocent name may hide a macro.
  var budget = totalInflateBudget;
  for (final e in zip.entries) {
    if (e.isDirectory || e.encrypted || budget <= 0) continue;
    final head = readMemberHead(src, e, cap: 8);
    budget -= head.length;
    if (!_startsWithOleMagic(head)) continue;
    if (macroNames.contains(e.name) || _isEmbeddingPath(e.name)) continue;
    out.add(
      Finding(
        id: 'ooxml.hidden_ole',
        severity: Severity.high,
        titleTr: 'Gizlenmiş OLE içeriği (olası makro)',
        reasonTr:
            '"${e.name}" adı masum ama baytları eski Office (OLE) imzası taşıyor; makro dosyaları bu şekilde saklanabilir.',
        evidence: Evidence(
          entryPath: e.name,
          offset: e.localOffset,
          bytesHex: hexOf(head, 8),
        ),
      ),
    );
  }

  // 3) [Content_Types].xml announces a VBA part although no vbaProject.bin was found.
  final types = zip.find('[Content_Types].xml');
  if (types == null) return out;
  final typesText = memberText(src, types);
  if (macroNames.isEmpty && typesText.contains(vbaContentType)) {
    out.add(
      Finding(
        id: 'ooxml.vba_content_type',
        severity: Severity.high,
        titleTr: 'Makro içerik türü bildirilmiş',
        reasonTr: 'Belge, VBA proje türünde bir parça bildiriyor.',
        evidence: Evidence(entryPath: types.name, offset: types.localOffset),
      ),
    );
  }

  // 4) The name says "no macros" (.docx) but the content is macro-enabled.
  final macroEnabled = typesText.toLowerCase().contains(macroEnabledWord);
  if (macroEnabled && macroFreeExtensions.contains(ctx.extension)) {
    out.add(
      Finding(
        id: 'ooxml.macro_ext_mismatch',
        severity: Severity.high,
        titleTr: 'Makrosuz uzantı, makrolu belge',
        reasonTr:
            'Dosya ".${ctx.extension}" adını taşıyor ama içeriği makro etkin bir Office belgesi.',
        evidence: const Evidence(entryPath: '[Content_Types].xml'),
      ),
    );
  }
  return out;
}

// Old Office files (doc, xls, ppt): we read the folder tree inside the OLE2 file.
List<Finding> _oldOfficeMacros(ScanContext ctx) {
  final entries = parseOle2(ctx.src);
  if (entries == null) return [];
  final paths = [for (final e in entries) e.path.toLowerCase()];

  // A "VBA" folder that holds "dir" and "_VBA_PROJECT" is the real macro store.
  OleEntry? vba;
  for (final e in entries) {
    final path = e.path.toLowerCase();
    if (e.type == 1 &&
        path.split('/').last == oleVbaFolder &&
        paths.contains('$path/dir') &&
        paths.contains('$path/_vba_project')) {
      vba = e;
      break;
    }
  }
  if (vba != null) {
    return [
      Finding(
        id: 'ole2.vba',
        severity: Severity.high,
        titleTr: 'Belgede makro (VBA) var',
        reasonTr:
            'Eski biçimli Office dosyasında "${vba.path}" makro deposu bulundu. Makrolar bilgisayarda program çalıştırabilir.',
        evidence: Evidence(entryPath: vba.path),
      ),
    ];
  }

  // Otherwise look for the other old macro folders.
  for (final e in entries) {
    final path = e.path.toLowerCase();
    if (oleMacroFolders.contains(path) || path.startsWith(oleMacroPrefix)) {
      return [
        Finding(
          id: 'ole2.macro_storage',
          severity: Severity.high,
          titleTr: 'Makro deposu bulundu',
          reasonTr:
              '"${e.path}" eski Office belgelerinde makro tutan bir depodur.',
          evidence: Evidence(entryPath: e.path),
        ),
      ];
    }
  }
  return [];
}

bool _startsWithOleMagic(Uint8List head) {
  if (head.length < oleMagic.length) return false;
  for (var i = 0; i < oleMagic.length; i++) {
    if (head[i] != oleMagic[i]) return false;
  }
  return true;
}

// Embedded objects live in an "embeddings" folder; check 9 reports those.
bool _isEmbeddingPath(String name) =>
    embeddingFolders.any((folder) => name.startsWith(folder));

// ---- Rules this check compares against ----

/// The macro container inside a new Office file.
const vbaProjectName = 'vbaproject.bin';

/// The content type that announces a VBA part.
const vbaContentType = 'application/vnd.ms-office.vbaProject';

/// Word in [Content_Types].xml that marks a macro-enabled document (docm, xlsm, pptm).
const macroEnabledWord = 'macroenabled';

/// Extensions that promise "no macros".
const macroFreeExtensions = {'docx', 'xlsx', 'pptx', 'dotx', 'xltx', 'potx'};

/// The first 8 bytes of every old Office (OLE2) file.
const oleMagic = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

/// Folders where Office keeps embedded objects (reported by check 9, not here).
const embeddingFolders = [
  'word/embeddings/',
  'xl/embeddings/',
  'ppt/embeddings/',
];

/// Old Office macro store: a folder called "VBA" with "dir" and "_VBA_PROJECT" inside.
const oleVbaFolder = 'vba';

/// Other old macro folders (lower case).
const oleMacroFolders = {'macros', '_vba_project_cur'};
const oleMacroPrefix = 'macros/';
