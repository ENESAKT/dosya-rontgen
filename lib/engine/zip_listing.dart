/// ZIP central-directory parser. LISTS entries only: nothing is ever extracted
/// or written to disk. Member heads are inflated in memory with hard caps.
library;

import 'dart:convert';
import 'dart:io' show RawZLibFilter;
import 'dart:typed_data';

import 'source.dart';

class ZipEntry {
  ZipEntry({
    required this.name,
    required this.flags,
    required this.method,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localOffset,
    required this.centralOffset,
  });

  final String name;
  final int flags;
  final int method;
  final int compressedSize;
  final int uncompressedSize;
  final int localOffset;
  final int centralOffset;

  bool get encrypted => flags & 1 != 0;
  bool get isDirectory => name.endsWith('/');
}

class ZipListing {
  ZipListing(this.entries, this.fileLength);

  final List<ZipEntry> entries;
  final int fileLength;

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
  while (p + 46 <= cd.length && _u32(cd, p) == 0x02014B50) {
    if (entries.length >= maxEntries) break;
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
        centralOffset: cdOffset + p,
      ),
    );
    p += 46 + nameLen + extraLen + commentLen;
  }
  return ZipListing(entries, len);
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
