// CHECK 3: Real file type
// Looks at:      the first bytes of the file (and the extension in the name)
// Function:      checkRealFileType()
// Compares with: signatureTable and extensionToTypes (at the bottom of this file)
// Caught when:   the content is a different type than the extension says, or the content is a program
library;

import 'dart:typed_data';

import '../../engine/source.dart';
import '../../engine/verdict.dart';
import '../check.dart';

const Check realFileTypeCheck = Check(
  number: 3,
  titleTr: 'Uzantı içerikle uyuşuyor mu',
  group: CheckGroup.nameTricks,
  run: checkRealFileType,
);

CheckResult checkRealFileType(ScanContext ctx) {
  final type =
      ctx.realType; // from the first bytes, already refined to apk / ooxml
  final ext = ctx.extension;
  final label = ctx.realTypeLabelTr;
  final proof = Evidence(offset: ctx.typeOffset, bytesHex: ctx.typeBytesHex);
  final findings = <Finding>[];

  // 1. A program is worth a notice even when its name is honest.
  if (dangerousTypes.contains(type)) {
    findings.add(
      Finding(
        id: 'file.executable',
        severity: Severity.medium,
        titleTr: 'Çalıştırılabilir program',
        reasonTr:
            '${label.split(' (').first} türünde. Telefonda çalışmasa bile bilgisayara iletildiğinde kod çalıştırabilir.',
        evidence: proof,
      ),
    );
  }

  // 2. The extension says one thing, the content says another.
  final allowed = extensionToTypes[ext];
  final contentKnown = type != 'unknown' && type != 'empty';
  if (allowed != null && contentKnown && !allowed.contains(type)) {
    // A plain ".zip" that holds an Office file or an APK is still a ZIP.
    final stillZip =
        allowed.contains('zip') && (type == 'ooxml' || type == 'apk');
    if (!stillZip) {
      final dangerous = dangerousTypes.contains(type);
      final sameGroup = _groupOf(type) == _groupOf(allowed.first);
      findings.add(
        Finding(
          id: 'type.mismatch',
          // program behind a harmless name = high, same group (PNG named .jpg) = low
          severity: dangerous
              ? Severity.high
              : (sameGroup ? Severity.low : Severity.medium),
          titleTr: 'Uzantı ile gerçek tür uyuşmuyor',
          reasonTr:
              'Ad ".$ext" diyor, ama dosyanın içeriği "$label". ${dangerous ? 'Çalıştırılabilir bir dosya masum bir uzantının arkasına saklanmış olabilir.' : 'Gönderen uzantıyı yanlış ya da kasıtlı değiştirmiş olabilir.'}',
          evidence: proof,
        ),
      );
    }
  }

  // Nothing to compare with: no extension, an extension not in the table, or unknown content.
  if (findings.isEmpty && (allowed == null || !contentKnown)) {
    return notNeeded(
      realFileTypeCheck,
      allowed == null
          ? 'Adda tanınan bir uzantı yok, bu yüzden içerikle karşılaştırılacak bir şey yok.'
          : 'İçerik tanınan bir türe benzemiyor, bu yüzden uzantıyla karşılaştırılacak bir şey yok.',
    );
  }

  return fromFindings(
    realFileTypeCheck,
    findings,
    passedWhyTr: 'Adın uzantısı ".$ext", içerik de buna uyan bir tür: $label.',
    foundTr:
        'Adın uzantısı ".${ext.isEmpty ? '(yok)' : ext}", dosyanın gerçek içeriği ise: $label.',
    adviceTr: 'açma, kaynağı tanımıyorsan sil.',
  );
}

/// Types in the same group are only a small mistake (PNG named .jpg).
String _groupOf(String type) => switch (type) {
  'png' || 'jpeg' || 'gif' || 'svg' => 'image',
  'pdf' || 'ooxml' || 'ole2' => 'document',
  'text' || 'html' => 'text',
  _ => type,
};

/// What the content really is, found from the first bytes only (never from the name).
class TypeMatch {
  const TypeMatch(this.id, this.labelTr, this.offset, this.bytesHex);
  final String id;
  final String labelTr;

  /// Where the proof was found, and the bytes that were found there.
  final int offset;
  final String bytesHex;
}

/// Order: magic-byte table, then Windows program ("MZ"), then a look at the text.
TypeMatch detectRealType(FileSource src) {
  final head = src.read(0, 4096);
  for (final sig in signatureTable) {
    if (_startsWith(head, sig.bytes)) {
      return TypeMatch(sig.id, sig.labelTr, 0, hexOf(head, sig.bytes.length));
    }
  }
  // "MZ" at the start: a Windows program. A real PE file also has "PE\0\0" where its header points.
  if (_startsWith(head, [0x4D, 0x5A])) {
    final label = _hasPeHeader(src, head)
        ? 'Windows programı (PE)'
        : 'Windows/DOS programı (MZ)';
    return TypeMatch('pe', label, 0, hexOf(head, 2));
  }
  return _sniffText(head);
}

bool _startsWith(Uint8List head, List<int> bytes) {
  if (head.length < bytes.length) return false;
  for (var i = 0; i < bytes.length; i++) {
    if (head[i] != bytes[i]) return false;
  }
  return true;
}

bool _hasPeHeader(FileSource src, Uint8List head) {
  if (head.length < 0x40) return false;
  final offset =
      head[0x3C] | (head[0x3D] << 8) | (head[0x3E] << 16) | (head[0x3F] << 24);
  if (offset <= 0) return false;
  return _startsWith(src.read(offset, 4), [0x50, 0x45, 0, 0]);
}

/// Text has no magic bytes, so the first characters are read: SVG, HTML or plain text.
TypeMatch _sniffText(Uint8List head) {
  if (head.isEmpty) return const TypeMatch('empty', 'Boş dosya', 0, '');
  final n = head.length < 1024 ? head.length : 1024;
  // A NUL byte means binary data.
  if (head.sublist(0, n).contains(0)) {
    return TypeMatch('unknown', 'Tanınmayan ikili veri', 0, hexOf(head, 8));
  }
  final bom = n >= 3 && head[0] == 0xEF && head[1] == 0xBB && head[2] == 0xBF;
  final text = String.fromCharCodes(head.sublist(bom ? 3 : 0, n))
      .toLowerCase()
      .trimLeft();
  final hex = hexOf(head, 8);
  if (text.startsWith('<svg') ||
      (text.startsWith('<?xml') && text.contains('<svg'))) {
    return TypeMatch('svg', 'SVG görseli (içerikten anlaşıldı)', 0, hex);
  }
  final isHtml =
      text.startsWith('<!doctype html') ||
      text.startsWith('<html') ||
      text.contains('<script') ||
      text.contains('<body') ||
      text.contains('<head');
  if (isHtml) {
    return TypeMatch('html', 'HTML sayfası (içerikten anlaşıldı)', 0, hex);
  }
  return TypeMatch('text', 'Düz metin (içerikten anlaşıldı)', 0, hex);
}

// ---- Rules this check compares against ----

/// A type that is recognised by bytes at the very start of the file.
class Signature {
  const Signature(this.id, this.labelTr, this.bytes);
  final String id;
  final String labelTr;
  final List<int> bytes;
}

/// The magic-byte table.
const List<Signature> signatureTable = [
  Signature('pdf', 'PDF belgesi', [0x25, 0x50, 0x44, 0x46, 0x2D]), // %PDF-
  // ZIP has three headers: normal, empty archive, split archive.
  Signature('zip', 'ZIP tabanlı arşiv', [0x50, 0x4B, 0x03, 0x04]),
  Signature('zip', 'ZIP tabanlı arşiv (boş)', [0x50, 0x4B, 0x05, 0x06]),
  Signature('zip', 'ZIP tabanlı arşiv (bölünmüş)', [0x50, 0x4B, 0x07, 0x08]),
  Signature('ole2', 'Eski Office / OLE2 belgesi', [
    0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, //
  ]),
  Signature('png', 'PNG görseli', [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  ]),
  Signature('jpeg', 'JPEG görseli', [0xFF, 0xD8, 0xFF]),
  Signature('gif', 'GIF görseli', [
    0x47,
    0x49,
    0x46,
    0x38,
    0x37,
    0x61,
  ]), // GIF87a
  Signature('gif', 'GIF görseli', [
    0x47,
    0x49,
    0x46,
    0x38,
    0x39,
    0x61,
  ]), // GIF89a
];

/// Types that can run code.
const dangerousTypes = {'pe', 'apk'};

/// Extensions that are normal for each real type. Extensions not listed are not checked.
final Map<String, Set<String>> extensionToTypes = _buildExtensionMap();

Map<String, Set<String>> _buildExtensionMap() {
  final m = <String, Set<String>>{};
  void add(Iterable<String> extensions, String type) {
    for (final e in extensions) {
      (m[e] ??= <String>{}).add(type);
    }
  }

  add(['pdf'], 'pdf');
  add(['png'], 'png');
  add(['jpg', 'jpeg', 'jpe', 'jfif'], 'jpeg');
  add(['gif'], 'gif');
  add(['doc', 'xls', 'ppt', 'msi', 'dot', 'xlt', 'pot', 'msg'], 'ole2');
  add(['exe', 'dll', 'scr', 'sys', 'cpl', 'ocx', 'efi', 'com'], 'pe');
  add(['apk', 'xapk'], 'apk');
  // Office files are ZIP files with a known folder layout.
  add([
    'docx', 'docm', 'dotx', 'dotm', 'xlsx', 'xlsm', 'xltx', 'xltm', 'xlsb', //
    'pptx', 'pptm', 'potx', 'potm', 'ppsx', 'ppsm',
  ], 'ooxml');
  // Other ZIP-based packages are plain ZIP for this app.
  add(['zip', 'jar', 'war', 'ear', 'ipa', 'epub', 'odt', 'ods', 'odp'], 'zip');
  add([
    'txt', 'log', 'csv', 'md', 'json', 'ini', 'cfg', 'xml', 'yaml', 'yml', //
    'js', 'vbs', 'bat', 'cmd', 'ps1', 'sh', 'hta', 'wsf', 'jse',
  ], 'text');
  add(['html', 'htm', 'xhtml'], 'html');
  add(['svg'], 'svg');
  return m;
}
