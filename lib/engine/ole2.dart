/// Minimal Compound File Binary (CFB / OLE2) directory walker for .doc/.xls/.ppt.
/// v1 only detects that VBA macro storage exists; it does not decompress VBA source.
/// Known limit: Excel 4.0 (XLM) macros live in BIFF sheets and are NOT detected here.
library;

import 'dart:typed_data';

import 'source.dart';
import 'verdict.dart';

class OleEntry {
  OleEntry(this.path, this.type, this.size);
  final String path;

  /// 1 storage, 2 stream, 5 root.
  final int type;
  final int size;
}

int _u16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);
int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

const _endOfChain = 0xFFFFFFFE;
const _free = 0xFFFFFFFF;

/// Returns the flattened directory tree, or null if the header is not a valid CFB.
List<OleEntry>? parseOle2(FileSource src) {
  final h = src.read(0, 512);
  if (h.length < 512 ||
      h[0] != 0xD0 ||
      h[1] != 0xCF ||
      _u16(h, 0x1C) != 0xFFFE) {
    return null;
  }
  final shift = _u16(h, 0x1E);
  if (shift != 9 && shift != 12) return null;
  final sectorSize = 1 << shift;
  int sectorOffset(int id) => (id + 1) << shift;

  final fatCount = _u32(h, 0x2C);
  final firstDir = _u32(h, 0x30);
  final firstDifat = _u32(h, 0x44);
  final difatCount = _u32(h, 0x48);
  if (fatCount > 4096) return null;

  // FAT sector ids: first 109 in the header, the rest via the DIFAT chain.
  final fatSectors = <int>[];
  for (var i = 0; i < 109 && fatSectors.length < fatCount; i++) {
    final id = _u32(h, 0x4C + i * 4);
    if (id == _free) break;
    fatSectors.add(id);
  }
  var difat = firstDifat;
  for (
    var n = 0;
    n < difatCount && difat < _endOfChain && fatSectors.length < fatCount;
    n++
  ) {
    final sec = src.read(sectorOffset(difat), sectorSize);
    if (sec.length < sectorSize) break;
    final per = sectorSize ~/ 4 - 1;
    for (var i = 0; i < per && fatSectors.length < fatCount; i++) {
      final id = _u32(sec, i * 4);
      if (id != _free) fatSectors.add(id);
    }
    difat = _u32(sec, per * 4);
  }
  final fat = <int>[];
  for (final fs in fatSectors) {
    final sec = src.read(sectorOffset(fs), sectorSize);
    for (var i = 0; i + 4 <= sec.length; i += 4) {
      fat.add(_u32(sec, i));
    }
  }

  // Directory chain.
  final dirBytes = BytesBuilder(copy: false);
  var s = firstDir;
  for (var n = 0; n < 4096 && s < _endOfChain && s < fat.length; n++) {
    dirBytes.add(src.read(sectorOffset(s), sectorSize));
    s = fat[s];
  }
  final dir = dirBytes.takeBytes();
  final count = dir.length ~/ 128;
  if (count == 0) return null;
  if (count > 20000) return null;

  String nameOf(int i) {
    final o = i * 128;
    var len = _u16(dir, o + 64);
    if (len < 2 || len > 64) return '';
    len -= 2;
    final units = <int>[];
    for (var k = 0; k < len; k += 2) {
      units.add(_u16(dir, o + k));
    }
    return String.fromCharCodes(units);
  }

  final out = <OleEntry>[];
  final seen = <int>{};
  void walk(int idx, String parent) {
    if (idx == _free || idx >= count || !seen.add(idx)) return;
    final o = idx * 128;
    walk(_u32(dir, o + 68), parent);
    final name = nameOf(idx);
    final type = dir[o + 66];
    final path = parent.isEmpty ? name : '$parent/$name';
    if (type != 0) out.add(OleEntry(path, type, _u32(dir, o + 120)));
    if (type == 1 || type == 5) walk(_u32(dir, o + 76), type == 5 ? '' : path);
    walk(_u32(dir, o + 72), parent);
  }

  // Root entry is index 0; its child tree holds everything else.
  seen.add(0);
  walk(_u32(dir, 76), '');
  return out;
}

/// Checks 8 and 9 for old Office files: macro storage and embedded objects.
List<Finding> checkOle2(List<OleEntry>? entries) {
  final out = <Finding>[];
  if (entries == null) return out;
  String lower(String s) => s.toLowerCase();
  final paths = entries.map((e) => lower(e.path)).toSet();

  String? vbaRoot;
  for (final e in entries) {
    if (e.type == 1 && lower(e.path.split('/').last) == 'vba') {
      final base = lower(e.path);
      if (paths.contains('$base/dir') && paths.contains('$base/_vba_project')) {
        vbaRoot = e.path;
        break;
      }
    }
  }
  if (vbaRoot != null) {
    out.add(
      Finding(
        id: 'ole2.vba',
        severity: Severity.high,
        titleTr: 'Belgede makro (VBA) var',
        reasonTr:
            'Eski biçimli Office dosyasında "$vbaRoot" makro deposu bulundu. Makrolar bilgisayarda program çalıştırabilir.',
        evidence: Evidence(entryPath: vbaRoot),
      ),
    );
  } else if (paths.any(
    (p) => p == 'macros' || p == '_vba_project_cur' || p.startsWith('macros/'),
  )) {
    final hit = entries.firstWhere(
      (e) =>
          lower(e.path) == 'macros' ||
          lower(e.path) == '_vba_project_cur' ||
          lower(e.path).startsWith('macros/'),
    );
    out.add(
      Finding(
        id: 'ole2.macro_storage',
        severity: Severity.high,
        titleTr: 'Makro deposu bulundu',
        reasonTr:
            '"${hit.path}" eski Office belgelerinde makro tutan bir depodur.',
        evidence: Evidence(entryPath: hit.path),
      ),
    );
  }
  final objPool = entries
      .where(
        (e) =>
            lower(e.path).startsWith('objectpool') ||
            lower(e.path).contains('ole10native'),
      )
      .toList();
  if (objPool.isNotEmpty) {
    out.add(
      Finding(
        id: 'ole2.embedded_object',
        severity: Severity.medium,
        titleTr: 'Gömülü nesne var',
        reasonTr:
            'Belgeye başka bir dosya ya da nesne gömülmüş ("${objPool.first.path}"); içinde program olabilir.',
        evidence: Evidence(entryPath: objPool.first.path),
      ),
    );
  }
  return out;
}
