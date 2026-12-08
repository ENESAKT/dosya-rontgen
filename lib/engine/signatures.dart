/// Real file type from the first bytes ("magic bytes"), never from the extension.
/// Only the types the 12 checks need are recognised; everything else is "unknown".
library;

import 'dart:typed_data';

import 'source.dart';
import 'verdict.dart';

/// A type that is recognised by bytes at the very start of the file.
class Signature {
  const Signature(this.id, this.labelTr, this.bytes);
  final String id;
  final String labelTr;
  final List<int> bytes;
}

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

/// Types that can run code (used for `file.executable` and the "dangerous" mismatch level).
const dangerousTypes = {'pe', 'apk'};

/// Extensions that are normal for a real type. Extensions not listed are not checked.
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

class TypeMatch {
  const TypeMatch(this.id, this.labelTr, this.offset, this.bytesHex);
  final String id;
  final String labelTr;

  /// Where the proof was found, and the bytes that were found there.
  final int offset;
  final String bytesHex;
}

bool _startsWith(Uint8List head, List<int> bytes) {
  if (head.length < bytes.length) return false;
  for (var i = 0; i < bytes.length; i++) {
    if (head[i] != bytes[i]) return false;
  }
  return true;
}

/// Detects the real type from content: signature table, then Windows program, then text.
TypeMatch detectType(FileSource src) {
  final head = src.read(0, 4096);
  for (final sig in signatureTable) {
    if (_startsWith(head, sig.bytes)) {
      return TypeMatch(sig.id, sig.labelTr, 0, hexOf(head, sig.bytes.length));
    }
  }
  // "MZ" at the start: Windows program. A real PE also has "PE\0\0" where the header points.
  if (_startsWith(head, [0x4D, 0x5A])) {
    return TypeMatch(
      'pe',
      _hasPeHeader(src, head)
          ? 'Windows programı (PE)'
          : 'Windows/DOS programı (MZ)',
      0,
      hexOf(head, 2),
    );
  }
  return _sniffText(head);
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
  final s = String.fromCharCodes(head.sublist(bom ? 3 : 0, n))
      .toLowerCase()
      .trimLeft();
  final hex = hexOf(head, 8);
  if (s.startsWith('<svg') || (s.startsWith('<?xml') && s.contains('<svg'))) {
    return TypeMatch('svg', 'SVG görseli (içerikten anlaşıldı)', 0, hex);
  }
  final isHtml =
      s.startsWith('<!doctype html') ||
      s.startsWith('<html') ||
      s.contains('<script') ||
      s.contains('<body') ||
      s.contains('<head');
  if (isHtml) {
    return TypeMatch('html', 'HTML sayfası (içerikten anlaşıldı)', 0, hex);
  }
  return TypeMatch('text', 'Düz metin (içerikten anlaşıldı)', 0, hex);
}
