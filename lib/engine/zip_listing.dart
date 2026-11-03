/// ZIP central-directory parser. LISTS entries only: nothing is ever extracted
/// or written to disk. Member heads are inflated in memory with hard caps.
library;

import 'dart:convert';
import 'dart:io' show RawZLibFilter;
import 'dart:typed_data';

import 'source.dart';
import 'verdict.dart';

class ZipEntry {
  ZipEntry({
    required this.name,
    required this.flags,
    required this.method,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localOffset,
    required this.hostOs,
    required this.externalAttrs,
    required this.centralOffset,
  });

  final String name;
  final int flags;
  final int method;
  final int compressedSize;
  final int uncompressedSize;
  final int localOffset;
  final int hostOs;
  final int externalAttrs;
  final int centralOffset;

  bool get encrypted => flags & 1 != 0;
  bool get isDirectory => name.endsWith('/');

  /// Unix host (3) with S_IFLNK in the high 16 bits of the external attributes.
  bool get isSymlink =>
      hostOs == 3 && ((externalAttrs >> 16) & 0xF000) == 0xA000;
}

class ZipListing {
  ZipListing(this.entries, this.fileLength, {this.truncated = false});

  final List<ZipEntry> entries;
  final int fileLength;
  final bool truncated;

  int get totalUncompressed =>
      entries.fold(0, (a, e) => a + e.uncompressedSize);

  /// Declared uncompressed bytes per byte of the file on disk.
  double get ratio => fileLength == 0 ? 0 : totalUncompressed / fileLength;

  ZipEntry? find(String name) {
    for (final e in entries) {
      if (e.name == name) return e;
    }
    return null;
  }

  bool has(String name) => find(name) != null;
}

const int maxEntries = 100000;
const int memberHeadCap = 64 * 1024;
const int totalInflateBudget = 5 * 1024 * 1024;

int _u16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);
int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);
int _u64(Uint8List b, int o) => _u32(b, o) | (_u32(b, o + 4) << 32);

/// Returns null when the file has no readable central directory.
ZipListing? parseZip(FileSource src) {
  final len = src.length;
  if (len < 22) return null;
  final tailLen = len < 65557 ? len : 65557;
  final tail = src.read(len - tailLen, tailLen);
  var eocd = -1;
  for (var i = tail.length - 22; i >= 0; i--) {
    if (tail[i] == 0x50 &&
        tail[i + 1] == 0x4B &&
        tail[i + 2] == 0x05 &&
        tail[i + 3] == 0x06) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) return null;
  var cdSize = _u32(tail, eocd + 12);
  var cdOffset = _u32(tail, eocd + 16);
  if ((_u16(tail, eocd + 10) == 0xFFFF ||
          cdOffset == 0xFFFFFFFF ||
          cdSize == 0xFFFFFFFF) &&
      eocd >= 20) {
    final loc = eocd - 20;
    if (_u32(tail, loc) == 0x07064B50) {
      final rec = src.read(_u64(tail, loc + 8), 56);
      if (rec.length == 56 && _u32(rec, 0) == 0x06064B50) {
        cdSize = _u64(rec, 40);
        cdOffset = _u64(rec, 48);
      }
    }
  }
  if (cdOffset >= len || cdSize > len) return null;
  final cd = src.read(cdOffset, cdSize);
  final entries = <ZipEntry>[];
  var p = 0;
  var truncated = false;
  while (p + 46 <= cd.length && _u32(cd, p) == 0x02014B50) {
    if (entries.length >= maxEntries) {
      truncated = true;
      break;
    }
    final flags = _u16(cd, p + 8);
    var csize = _u32(cd, p + 20);
    var usize = _u32(cd, p + 24);
    final nameLen = _u16(cd, p + 28);
    final extraLen = _u16(cd, p + 30);
    final commentLen = _u16(cd, p + 32);
    var lofs = _u32(cd, p + 42);
    if (p + 46 + nameLen + extraLen + commentLen > cd.length) break;
    final nameBytes = Uint8List.sublistView(cd, p + 46, p + 46 + nameLen);
    final name = (flags & 0x800 != 0)
        ? utf8.decode(nameBytes, allowMalformed: true)
        : _decodeName(nameBytes);
    // Zip64 extra field (id 0x0001): values exist only for fields set to 0xFFFFFFFF, in fixed order.
    var e = p + 46 + nameLen;
    final eEnd = e + extraLen;
    while (e + 4 <= eEnd) {
      final id = _u16(cd, e);
      final sz = _u16(cd, e + 2);
      if (id == 0x0001) {
        var q = e + 4;
        if (usize == 0xFFFFFFFF && q + 8 <= eEnd) {
          usize = _u64(cd, q);
          q += 8;
        }
        if (csize == 0xFFFFFFFF && q + 8 <= eEnd) {
          csize = _u64(cd, q);
          q += 8;
        }
        if (lofs == 0xFFFFFFFF && q + 8 <= eEnd) lofs = _u64(cd, q);
      }
      e += 4 + sz;
    }
    entries.add(
      ZipEntry(
        name: name,
        flags: flags,
        method: _u16(cd, p + 10),
        compressedSize: csize,
        uncompressedSize: usize,
        localOffset: lofs,
        hostOs: cd[p + 5],
        externalAttrs: _u32(cd, p + 38),
        centralOffset: cdOffset + p,
      ),
    );
    p += 46 + nameLen + extraLen + commentLen;
  }
  return ZipListing(entries, len, truncated: truncated);
}

String _decodeName(Uint8List b) {
  try {
    return utf8.decode(b);
  } on FormatException {
    return latin1.decode(b);
  }
}

/// Reads at most [cap] bytes of a member, decompressing in memory (stored/deflate only).
/// Returns an empty list for encrypted or unsupported members. Never touches disk.
Uint8List readMemberHead(
  FileSource src,
  ZipEntry e, {
  int cap = memberHeadCap,
}) {
  if (e.encrypted || e.isDirectory || e.uncompressedSize == 0) {
    return Uint8List(0);
  }
  final lh = src.read(e.localOffset, 30);
  if (lh.length < 30 || _u32(lh, 0) != 0x04034B50) return Uint8List(0);
  final dataStart = e.localOffset + 30 + _u16(lh, 26) + _u16(lh, 28);
  if (e.method == 0) {
    final n = e.compressedSize < cap ? e.compressedSize : cap;
    return Uint8List.fromList(src.read(dataStart, n));
  }
  if (e.method != 8) return Uint8List(0);
  final filter = RawZLibFilter.inflateFilter(raw: true);
  final out = BytesBuilder(copy: false);
  var read = 0;
  try {
    while (out.length < cap && read < e.compressedSize) {
      final want = e.compressedSize - read < 16384
          ? e.compressedSize - read
          : 16384;
      final chunk = src.read(dataStart + read, want);
      if (chunk.isEmpty) break;
      read += chunk.length;
      filter.process(chunk, 0, chunk.length);
      List<int>? piece;
      while (out.length < cap &&
          (piece = filter.processed(flush: false)) != null &&
          piece!.isNotEmpty) {
        out.add(piece);
      }
    }
  } on Object {
    // Corrupt or hostile stream: keep what was produced so far.
  }
  final all = out.takeBytes();
  return all.length > cap ? Uint8List.sublistView(all, 0, cap) : all;
}

String memberText(FileSource src, ZipEntry e, {int cap = 512 * 1024}) =>
    utf8.decode(readMemberHead(src, e, cap: cap), allowMalformed: true);

// ---------------------------------------------------------------- rules

const docExts = {
  'pdf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
  'jpg',
  'jpeg',
  'png',
  'gif',
  'txt',
  'rtf',
  'mp3',
  'mp4',
  'zip',
};
const execExts = {
  'exe',
  'scr',
  'bat',
  'cmd',
  'js',
  'jse',
  'vbs',
  'vbe',
  'wsf',
  'lnk',
  'apk',
  'msi',
  'jar',
  'hta',
  'ps1',
  'com',
  'pif',
  'cpl',
  'dll',
  'sh',
};

String extOf(String name) {
  final base = name.split(RegExp(r'[\\/]')).last;
  final i = base.lastIndexOf('.');
  return i < 0 ? '' : base.substring(i + 1).toLowerCase();
}

bool isDoubleExtension(String name) {
  final parts = name.split(RegExp(r'[\\/]')).last.toLowerCase().split('.');
  if (parts.length < 3) return false;
  return docExts.contains(parts[parts.length - 2]) &&
      execExts.contains(parts.last);
}

bool _isExecMagic(Uint8List h) {
  if (h.length >= 2 && h[0] == 0x4D && h[1] == 0x5A) return true;
  if (h.length >= 4 &&
      h[0] == 0x7F &&
      h[1] == 0x45 &&
      h[2] == 0x4C &&
      h[3] == 0x46) {
    return true;
  }
  if (h.length >= 4 &&
      ((h[0] == 0xFE && h[1] == 0xED && h[2] == 0xFA) ||
          (h[0] == 0xCF && h[1] == 0xFA && h[2] == 0xED))) {
    return true;
  }
  if (h.length >= 4 &&
      h[0] == 0x64 &&
      h[1] == 0x65 &&
      h[2] == 0x78 &&
      h[3] == 0x0A) {
    return true;
  }
  return false;
}

final _apkAllowed = RegExp(r'^(classes\d*\.dex|lib/[^/]+/[^/]+\.so)$');

/// Structural findings for any ZIP-based file. [container] is `apk`, `jar`, `ooxml` or `zip`.
List<Finding> zipFindings(
  FileSource src,
  ZipListing zl, {
  String container = 'zip',
}) {
  final out = <Finding>[];

  for (final e in zl.entries) {
    final n = e.name;
    final slip =
        n.split(RegExp(r'[\\/]')).contains('..') ||
        n.startsWith('/') ||
        n.startsWith('\\') ||
        RegExp(r'^[A-Za-z]:').hasMatch(n) ||
        n.contains('\u0000');
    if (slip) {
      out.add(
        Finding(
          id: 'zip.slip',
          severity: Severity.high,
          titleTr: 'Zip Slip: tehlikeli yol',
          reasonTr:
              'Arşivdeki "$n" girdisi üst klasöre ya da sistemin kök yoluna çıkıyor. Zayıf bir açma aracı dosyayı istediği yere yazabilir.',
          evidence: Evidence(entryPath: n, offset: e.centralOffset),
        ),
      );
    }
    if (e.isSymlink) {
      out.add(
        Finding(
          id: 'zip.symlink',
          severity: Severity.medium,
          titleTr: 'Sembolik bağ girdisi',
          reasonTr:
              '"$n" bir sembolik bağ. Açılırken arşiv dışındaki dosyalara yönlendirebilir.',
          evidence: Evidence(entryPath: n, offset: e.centralOffset),
        ),
      );
    }
    if (isDoubleExtension(n)) {
      out.add(
        Finding(
          id: 'zip.double_ext',
          severity: Severity.high,
          titleTr: 'Arşiv içinde çift uzantılı dosya',
          reasonTr:
              '"$n" belge gibi görünüp çalıştırılabilir olarak bitiyor; kullanıcıyı kandırmak için kullanılan bir numara.',
          evidence: Evidence(entryPath: n, offset: e.centralOffset),
        ),
      );
    }
    if (n.length > 255) {
      out.add(
        Finding(
          id: 'zip.long_name',
          severity: Severity.low,
          titleTr: 'Çok uzun dosya adı',
          reasonTr: 'Bir girdinin adı 255 karakteri aşıyor; bazı araçlarda hata ya da gizleme için kullanılır.',
          evidence: Evidence(offset: e.centralOffset),
        ),
      );
    }
  }

  final encrypted = zl.entries.where((e) => e.encrypted).toList();
  if (encrypted.isNotEmpty) {
    out.add(
      Finding(
        id: 'zip.encrypted',
        severity: Severity.medium,
        titleTr: 'Şifreli girdiler var',
        reasonTr:
            '${encrypted.length} girdi şifreli; içeriği tarayıcılardan ve bu uygulamadan gizlenmiş olur.',
        evidence: Evidence(
          entryPath: encrypted.first.name,
          offset: encrypted.first.centralOffset,
        ),
      ),
    );
  }

  if (zl.entries.length > 10000) {
    out.add(
      Finding(
        id: 'zip.many_entries',
        severity: Severity.low,
        titleTr: 'Çok sayıda girdi',
        reasonTr:
            'Arşivde ${zl.entries.length} girdi var; aşırı büyük arşivler sistemi yorabilir.',
        evidence: const Evidence(offset: 0),
      ),
    );
  }

  final ratio = zl.ratio;
  if (ratio > 100 || zl.totalUncompressed > (1 << 30)) {
    final mb = (zl.totalUncompressed / (1 << 20)).toStringAsFixed(0);
    out.add(
      Finding(
        id: 'zip.bomb',
        severity: Severity.high,
        titleTr: 'Zip bombası belirtisi',
        reasonTr:
            'Dosya diskte küçük ama açılınca yaklaşık $mb MB olacak (oran ${ratio.toStringAsFixed(0)}:1). Açılırsa cihazın belleğini ve diskini doldurabilir.',
        evidence: Evidence(
          offset: 0,
          bytesHex: 'ratio=${ratio.toStringAsFixed(1)}',
        ),
      ),
    );
  }

  // Overlapping local entries (overlap bombs). The range end ignores the local extra field, so it is a lower bound.
  final byOffset = [...zl.entries]
    ..sort((a, b) => a.localOffset.compareTo(b.localOffset));
  for (var i = 0; i + 1 < byOffset.length; i++) {
    final a = byOffset[i];
    final b = byOffset[i + 1];
    if (b.localOffset != a.localOffset &&
        b.localOffset < a.localOffset + 30 + a.name.length + a.compressedSize) {
      out.add(
        Finding(
          id: 'zip.overlap',
          severity: Severity.high,
          titleTr: 'Üst üste binen girdiler',
          reasonTr: 'İki girdi dosyada aynı baytları paylaşıyor; küçük bir arşivden devasa veri üreten "overlap bomb" tekniği.',
          evidence: Evidence(entryPath: b.name, offset: b.localOffset),
        ),
      );
      break;
    }
  }

  // Nested executables by name and by member magic (renamed payloads), within a total inflate budget.
  var budget = totalInflateBudget;
  for (final e in zl.entries) {
    if (e.isDirectory || e.encrypted) continue;
    if (container == 'apk' && _apkAllowed.hasMatch(e.name)) continue;
    if (container == 'jar' && e.name.endsWith('.class')) continue;
    final ext = extOf(e.name);
    final byName =
        execExts.contains(ext) && !(ext == 'js' && container != 'zip');
    var byMagic = false;
    if (budget > 0 && e.uncompressedSize > 0) {
      final head = readMemberHead(src, e, cap: 64);
      budget -= head.length;
      byMagic = _isExecMagic(head);
    }
    if (!byName && !byMagic) continue;
    final disguised = byMagic && !execExts.contains(ext);
    out.add(
      Finding(
        id: container == 'apk' && disguised
            ? 'apk.hidden_code'
            : 'zip.nested_exec',
        severity: container == 'apk' && disguised
            ? Severity.high
            : Severity.medium,
        titleTr: disguised
            ? 'Gizlenmiş çalıştırılabilir içerik'
            : 'Arşiv içinde çalıştırılabilir dosya',
        reasonTr: disguised
            ? '"${e.name}" uzantısı masum görünüyor ama baytları bir program imzası taşıyor.'
            : '"${e.name}" çalıştırılabilir bir dosya türü; arşivden çıkarıp açan biri kod çalıştırabilir.',
        evidence: Evidence(entryPath: e.name, offset: e.localOffset),
      ),
    );
  }
  return out;
}
