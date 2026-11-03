/// Data-driven magic-byte table. Adding a type = adding a row.
library;

import 'dart:typed_data';

import 'source.dart';
import 'verdict.dart';

/// One byte pattern at a fixed offset. A signature matches when ALL probes match.
class Probe {
  const Probe(this.offset, this.bytes);
  final int offset;
  final List<int> bytes;
}

enum TypeFamily {
  image,
  document,
  archive,
  executable,
  diskImage,
  shortcut,
  text,
  media,
  data,
}

class Signature {
  const Signature({
    required this.id,
    required this.labelTr,
    required this.family,
    required this.probes,
    required this.extensions,
  });

  final String id;
  final String labelTr;
  final TypeFamily family;
  final List<Probe> probes;

  /// Extensions that legitimately carry this content.
  final Set<String> extensions;
}

List<int> _s(String s) => s.codeUnits;

const _exeExt = {'exe', 'dll', 'scr', 'sys', 'cpl', 'ocx', 'efi', 'com', 'mui'};

final List<Signature> signatureTable = [
  Signature(
    id: 'pdf',
    labelTr: 'PDF belgesi',
    family: TypeFamily.document,
    probes: [Probe(0, _s('%PDF-'))],
    extensions: {'pdf'},
  ),
  const Signature(
    id: 'zip',
    labelTr: 'ZIP tabanlı arşiv',
    family: TypeFamily.archive,
    probes: [
      Probe(0, [0x50, 0x4B, 0x03, 0x04]),
    ],
    extensions: {'zip'},
  ),
  const Signature(
    id: 'zip',
    labelTr: 'ZIP tabanlı arşiv (boş)',
    family: TypeFamily.archive,
    probes: [
      Probe(0, [0x50, 0x4B, 0x05, 0x06]),
    ],
    extensions: {'zip'},
  ),
  const Signature(
    id: 'zip',
    labelTr: 'ZIP tabanlı arşiv (bölünmüş)',
    family: TypeFamily.archive,
    probes: [
      Probe(0, [0x50, 0x4B, 0x07, 0x08]),
    ],
    extensions: {'zip'},
  ),
  const Signature(
    id: 'ole2',
    labelTr: 'Eski Office / OLE2 belgesi',
    family: TypeFamily.document,
    probes: [
      Probe(0, [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]),
    ],
    extensions: {'doc', 'xls', 'ppt', 'msi', 'dot', 'xlt', 'pot', 'msg'},
  ),
  Signature(
    id: 'rar',
    labelTr: 'RAR arşivi',
    family: TypeFamily.archive,
    probes: [
      Probe(0, [0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00]),
    ],
    extensions: {'rar'},
  ),
  Signature(
    id: 'rar',
    labelTr: 'RAR5 arşivi',
    family: TypeFamily.archive,
    probes: [
      Probe(0, [0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00]),
    ],
    extensions: {'rar'},
  ),
  const Signature(
    id: '7z',
    labelTr: '7-Zip arşivi',
    family: TypeFamily.archive,
    probes: [
      Probe(0, [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]),
    ],
    extensions: {'7z'},
  ),
  const Signature(
    id: 'elf',
    labelTr: 'ELF programı (Linux/Android)',
    family: TypeFamily.executable,
    probes: [
      Probe(0, [0x7F, 0x45, 0x4C, 0x46]),
    ],
    extensions: {'so', 'elf', 'o', 'bin', 'out'},
  ),
  const Signature(
    id: 'macho',
    labelTr: 'Mach-O programı (macOS/iOS)',
    family: TypeFamily.executable,
    probes: [
      Probe(0, [0xFE, 0xED, 0xFA, 0xCE]),
    ],
    extensions: {'dylib', 'o', 'bin'},
  ),
  const Signature(
    id: 'macho',
    labelTr: 'Mach-O programı (macOS/iOS)',
    family: TypeFamily.executable,
    probes: [
      Probe(0, [0xFE, 0xED, 0xFA, 0xCF]),
    ],
    extensions: {'dylib', 'o', 'bin'},
  ),
  const Signature(
    id: 'macho',
    labelTr: 'Mach-O programı (macOS/iOS)',
    family: TypeFamily.executable,
    probes: [
      Probe(0, [0xCE, 0xFA, 0xED, 0xFE]),
    ],
    extensions: {'dylib', 'o', 'bin'},
  ),
  const Signature(
    id: 'macho',
    labelTr: 'Mach-O programı (macOS/iOS)',
    family: TypeFamily.executable,
    probes: [
      Probe(0, [0xCF, 0xFA, 0xED, 0xFE]),
    ],
    extensions: {'dylib', 'o', 'bin'},
  ),
  // CA FE BA BE is shared by Mach-O fat binaries and Java class files; resolved in detectType().
  const Signature(
    id: 'cafebabe',
    labelTr: 'Mach-O (fat) veya Java sınıf dosyası',
    family: TypeFamily.executable,
    probes: [
      Probe(0, [0xCA, 0xFE, 0xBA, 0xBE]),
    ],
    extensions: {'class', 'dylib', 'bin'},
  ),
  Signature(
    id: 'iso',
    labelTr: 'Disk görüntüsü (ISO 9660)',
    family: TypeFamily.diskImage,
    probes: [Probe(0x8001, _s('CD001'))],
    extensions: {'iso', 'img'},
  ),
  Signature(
    id: 'iso',
    labelTr: 'Disk görüntüsü (ISO 9660)',
    family: TypeFamily.diskImage,
    probes: [Probe(0x8801, _s('CD001'))],
    extensions: {'iso', 'img'},
  ),
  Signature(
    id: 'iso',
    labelTr: 'Disk görüntüsü (ISO 9660)',
    family: TypeFamily.diskImage,
    probes: [Probe(0x9001, _s('CD001'))],
    extensions: {'iso', 'img'},
  ),
  const Signature(
    id: 'png',
    labelTr: 'PNG görseli',
    family: TypeFamily.image,
    probes: [
      Probe(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
    ],
    extensions: {'png'},
  ),
  const Signature(
    id: 'jpeg',
    labelTr: 'JPEG görseli',
    family: TypeFamily.image,
    probes: [
      Probe(0, [0xFF, 0xD8, 0xFF]),
    ],
    extensions: {'jpg', 'jpeg', 'jpe', 'jfif'},
  ),
  Signature(
    id: 'gif',
    labelTr: 'GIF görseli',
    family: TypeFamily.image,
    probes: [Probe(0, _s('GIF87a'))],
    extensions: {'gif'},
  ),
  Signature(
    id: 'gif',
    labelTr: 'GIF görseli',
    family: TypeFamily.image,
    probes: [Probe(0, _s('GIF89a'))],
    extensions: {'gif'},
  ),
  const Signature(
    id: 'gzip',
    labelTr: 'gzip arşivi',
    family: TypeFamily.archive,
    probes: [
      Probe(0, [0x1F, 0x8B]),
    ],
    extensions: {'gz', 'tgz'},
  ),
  Signature(
    id: 'bzip2',
    labelTr: 'bzip2 arşivi',
    family: TypeFamily.archive,
    probes: [Probe(0, _s('BZh'))],
    extensions: {'bz2'},
  ),
  const Signature(
    id: 'dex',
    labelTr: 'Dalvik (DEX) kodu',
    family: TypeFamily.executable,
    probes: [
      Probe(0, [0x64, 0x65, 0x78, 0x0A]),
      Probe(7, [0x00]),
    ],
    extensions: {'dex'},
  ),
  Signature(
    id: 'rtf',
    labelTr: 'RTF belgesi',
    family: TypeFamily.document,
    probes: [Probe(0, _s('{\\rtf1'))],
    extensions: {'rtf'},
  ),
  Signature(
    id: 'sqlite',
    labelTr: 'SQLite veritabanı',
    family: TypeFamily.data,
    probes: [
      Probe(0, [...'SQLite format 3'.codeUnits, 0]),
    ],
    extensions: {'db', 'sqlite', 'sqlite3'},
  ),
  const Signature(
    id: 'lnk',
    labelTr: 'Windows kısayolu (LNK)',
    family: TypeFamily.shortcut,
    probes: [
      Probe(0, [0x4C, 0x00, 0x00, 0x00]),
      Probe(4, [
        0x01,
        0x14,
        0x02,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0xC0,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0x46,
      ]),
    ],
    extensions: {'lnk'},
  ),
  Signature(
    id: 'tar',
    labelTr: 'TAR arşivi',
    family: TypeFamily.archive,
    probes: [Probe(257, _s('ustar'))],
    extensions: {'tar'},
  ),
  Signature(
    id: 'mp4',
    labelTr: 'MP4/MOV medyası',
    family: TypeFamily.media,
    probes: [Probe(4, _s('ftyp'))],
    extensions: {'mp4', 'mov', 'm4a', 'm4v', '3gp', 'heic', 'heif'},
  ),
  Signature(
    id: 'mp3',
    labelTr: 'MP3 sesi',
    family: TypeFamily.media,
    probes: [Probe(0, _s('ID3'))],
    extensions: {'mp3'},
  ),
];

/// Extensions that legitimately hold a ZIP container with a refined type.
const ooxmlExtensions = {
  'docx',
  'docm',
  'dotx',
  'dotm',
  'xlsx',
  'xlsm',
  'xltx',
  'xltm',
  'xlsb',
  'pptx',
  'pptm',
  'potx',
  'potm',
  'ppsx',
  'ppsm',
};

/// Extension -> real-type ids that are acceptable for it. Unknown extensions are not checked.
final Map<String, Set<String>> extensionToTypes = _buildExtMap();

Map<String, Set<String>> _buildExtMap() {
  final m = <String, Set<String>>{};
  void add(String ext, String id) => (m[ext] ??= <String>{}).add(id);
  for (final s in signatureTable) {
    for (final e in s.extensions) {
      add(e, s.id);
    }
  }
  for (final e in _exeExt) {
    add(e, 'pe');
  }
  for (final e in ooxmlExtensions) {
    add(e, 'ooxml');
  }
  // ZIP-based containers: all are ZIP on disk, refined by contents.
  for (final e in ['apk', 'xapk']) {
    add(e, 'apk');
  }
  for (final e in ['jar', 'war', 'ear']) {
    add(e, 'jar');
  }
  add('ipa', 'ipa');
  for (final e in ['epub', 'odt', 'ods', 'odp', 'xpi', 'aar', 'zip']) {
    add(e, 'zip');
  }
  for (final e in [
    'txt',
    'log',
    'csv',
    'md',
    'json',
    'ini',
    'cfg',
    'xml',
    'yaml',
    'yml',
  ]) {
    add(e, 'text');
  }
  for (final e in ['html', 'htm', 'xhtml']) {
    add(e, 'html');
  }
  add('svg', 'svg');
  for (final e in [
    'js',
    'vbs',
    'bat',
    'cmd',
    'ps1',
    'sh',
    'hta',
    'wsf',
    'jse',
  ]) {
    add(e, 'script');
    add(e, 'text');
  }
  add('webp', 'webp');
  return m;
}

class TypeMatch {
  const TypeMatch(
    this.signature,
    this.id,
    this.labelTr,
    this.family,
    this.offset,
    this.bytesHex,
  );
  final Signature? signature;
  final String id;
  final String labelTr;
  final TypeFamily family;
  final int offset;
  final String bytesHex;
}

bool _probeMatches(FileSource src, Uint8List head, Probe p) {
  final Uint8List data;
  if (p.offset + p.bytes.length <= head.length) {
    data = Uint8List.sublistView(head, p.offset, p.offset + p.bytes.length);
  } else {
    data = src.read(p.offset, p.bytes.length);
  }
  if (data.length != p.bytes.length) return false;
  for (var i = 0; i < data.length; i++) {
    if (data[i] != p.bytes[i]) return false;
  }
  return true;
}

/// Detects the real type from content, never from the extension.
TypeMatch detectType(FileSource src) {
  final head = src.read(0, 4096);
  for (final sig in signatureTable) {
    if (!sig.probes.every((p) => _probeMatches(src, head, p))) continue;
    final first = sig.probes.first;
    final hex = hexOf(src.read(first.offset, first.bytes.length), 16);
    var id = sig.id;
    var label = sig.labelTr;
    var family = sig.family;
    if (id == 'cafebabe') {
      // Fat Mach-O stores a small architecture count next to the magic; class files store a version >= 45.
      final n = head.length >= 8
          ? (head[4] << 24) | (head[5] << 16) | (head[6] << 8) | head[7]
          : 0;
      if (n > 0 && n < 20) {
        id = 'macho';
        label = 'Mach-O programı (fat, macOS/iOS)';
      } else {
        id = 'class';
        label = 'Java sınıf dosyası';
      }
    }
    return TypeMatch(sig, id, label, family, first.offset, hex);
  }
  // MZ / PE
  if (head.length >= 2 && head[0] == 0x4D && head[1] == 0x5A) {
    var isPe = false;
    if (head.length >= 0x40) {
      final lfanew =
          head[0x3C] |
          (head[0x3D] << 8) |
          (head[0x3E] << 16) |
          (head[0x3F] << 24);
      final sig = src.read(lfanew, 4);
      isPe =
          lfanew > 0 &&
          sig.length == 4 &&
          sig[0] == 0x50 &&
          sig[1] == 0x45 &&
          sig[2] == 0 &&
          sig[3] == 0;
    }
    return TypeMatch(
      null,
      'pe',
      isPe ? 'Windows programı (PE)' : 'Windows/DOS programı (MZ)',
      TypeFamily.executable,
      0,
      hexOf(head, 2),
    );
  }
  final textType = sniffText(head);
  if (textType != null) return textType;
  return TypeMatch(
    null,
    'unknown',
    'Tanınmayan ikili veri',
    TypeFamily.data,
    0,
    hexOf(head, 8),
  );
}

/// Text-based types have no magic bytes; they are sniffed and reported as "content sniffed".
TypeMatch? sniffText(Uint8List head) {
  if (head.isEmpty) {
    return const TypeMatch(null, 'empty', 'Boş dosya', TypeFamily.data, 0, '');
  }
  var nul = 0;
  final n = head.length < 1024 ? head.length : 1024;
  for (var i = 0; i < n; i++) {
    if (head[i] == 0) nul++;
  }
  if (nul > 0) return null;
  var start = 0;
  if (n >= 3 && head[0] == 0xEF && head[1] == 0xBB && head[2] == 0xBF) {
    start = 3;
  }
  final s = String.fromCharCodes(head.sublist(start, n))
      .toLowerCase()
      .trimLeft();
  final hex = hexOf(head, 8);
  if (s.startsWith('#!')) {
    return TypeMatch(
      null,
      'script',
      'Komut dosyası (içerikten anlaşıldı)',
      TypeFamily.text,
      0,
      hex,
    );
  }
  if (s.startsWith('<svg') || (s.startsWith('<?xml') && s.contains('<svg'))) {
    return TypeMatch(
      null,
      'svg',
      'SVG görseli (içerikten anlaşıldı)',
      TypeFamily.image,
      0,
      hex,
    );
  }
  if (s.startsWith('<!doctype html') ||
      s.startsWith('<html') ||
      s.contains('<script') ||
      s.contains('<body') ||
      s.contains('<head')) {
    return TypeMatch(
      null,
      'html',
      'HTML sayfası (içerikten anlaşıldı)',
      TypeFamily.text,
      0,
      hex,
    );
  }
  return TypeMatch(
    null,
    'text',
    'Düz metin (içerikten anlaşıldı)',
    TypeFamily.text,
    0,
    hex,
  );
}
