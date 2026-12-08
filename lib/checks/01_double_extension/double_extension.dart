// CHECK 1: Double extension
// Looks at:      the file name, and the names of the files inside a ZIP
// Function:      checkDoubleExtension()
// Compares with: documentExtensions and programExtensions (at the bottom of this file)
// Caught when:   a name ends like "invoice.pdf.exe" (document extension, then program extension)
library;

import '../../engine/verdict.dart';
import '../check.dart';

const Check doubleExtensionCheck = Check(
  number: 1,
  titleTr: 'Çift uzantı var mı',
  group: CheckGroup.nameTricks,
  run: checkDoubleExtension,
);

CheckResult checkDoubleExtension(ScanContext ctx) {
  final findings = <Finding>[];

  // 1. The name of the file itself.
  final name = ctx.displayName;
  final parts = _splitDoubleExtension(name);
  if (parts != null) {
    findings.add(
      Finding(
        id: 'name.double_ext',
        severity: Severity.high,
        titleTr: 'Çift uzantı',
        reasonTr:
            '"$name" belge uzantısı (.${parts.doc}) ile başlayıp çalıştırılabilir uzantıyla (.${parts.program}) bitiyor.',
        evidence: Evidence(
          offset: _cleanName(name).lastIndexOf('.${parts.doc}'),
          bytesHex: name,
        ),
      ),
    );
  }

  // 2. The names of the files inside a ZIP (only the list is read, nothing is extracted).
  for (final entry in ctx.zip?.entries ?? const []) {
    if (_splitDoubleExtension(entry.name) == null) continue;
    findings.add(
      Finding(
        id: 'zip.double_ext',
        severity: Severity.high,
        titleTr: 'Arşiv içinde çift uzantılı dosya',
        reasonTr:
            '"${entry.name}" belge gibi görünüp çalıştırılabilir olarak bitiyor; kullanıcıyı kandırmak için kullanılan bir numara.',
        evidence: Evidence(entryPath: entry.name, offset: entry.centralOffset),
      ),
    );
  }

  return fromFindings(
    doubleExtensionCheck,
    findings,
    passedWhyTr: 'Adda ".pdf.exe" gibi ikinci bir uzantı yok.',
    foundTr: parts != null
        ? 'Dosyanın adı "$name": belge gibi görünen uzantıdan sonra bir program uzantısı geliyor.'
        : 'ZIP içinde belge gibi görünen ama program olarak biten bir dosya adı var.',
    adviceTr: 'açma, kaynağı tanımıyorsan sil.',
  );
}

/// Name in lower case, without invisible characters, without folders.
String _cleanName(String name) =>
    name.replaceAll(invisibleNameChars, '').toLowerCase();

/// For "invoice.pdf.exe" returns ("pdf", "exe"). Returns null when the name is not
/// "document extension + program extension".
({String doc, String program})? _splitDoubleExtension(String name) {
  final base = _cleanName(name).split(RegExp(r'[\\/]')).last;
  final parts = base.split('.');
  if (parts.length < 3) return null;
  final doc = parts[parts.length - 2].trim();
  final program = parts.last.trim();
  if (documentExtensions.contains(doc) && programExtensions.contains(program)) {
    return (doc: doc, program: program);
  }
  return null;
}

// ---- Rules this check compares against ----

/// Extensions that look like harmless documents.
const documentExtensions = {
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', //
  'jpg', 'jpeg', 'png', 'gif', 'txt', 'rtf', 'mp3', 'mp4', 'zip',
};

/// Extensions that run code when opened.
const programExtensions = {
  'exe', 'scr', 'bat', 'cmd', 'js', 'jse', 'vbs', 'vbe', 'wsf', 'lnk', //
  'apk', 'msi', 'jar', 'hta', 'ps1', 'com', 'pif', 'cpl', 'dll', 'sh',
};
