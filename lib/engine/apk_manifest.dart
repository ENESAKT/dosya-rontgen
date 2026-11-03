/// Android binary XML (AXML) reader: extracts the package name and requested
/// permissions from a compiled AndroidManifest.xml. Format reference: AOSP
/// ResourceTypes.h (chunk types 0x0001 string pool, 0x0102 start element).
///
/// TODO: resources referenced by id (e.g. @string/app_name labels) are not
/// resolved because that needs resources.arsc; only literal values are read.
/// TODO: APK signature scheme (v1 vs signing block) is not checked yet.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'verdict.dart';

class ApkManifestInfo {
  ApkManifestInfo({
    this.packageName,
    this.permissions = const [],
    this.debuggable = false,
    this.activityCount = 0,
    this.serviceCount = 0,
  });
  final String? packageName;
  final List<String> permissions;
  final bool debuggable;
  final int activityCount;
  final int serviceCount;
}

int _u16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);
int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

List<String> _readStringPool(Uint8List b, int chunk) {
  final count = _u32(b, chunk + 8);
  final flags = _u32(b, chunk + 16);
  final stringsStart = _u32(b, chunk + 20);
  final isUtf8 = flags & 0x100 != 0;
  final headerSize = _u16(b, chunk + 2);
  final out = <String>[];
  if (count > 200000) return out;
  for (var i = 0; i < count; i++) {
    final off = chunk + stringsStart + _u32(b, chunk + headerSize + i * 4);
    if (off < 0 || off + 2 > b.length) {
      out.add('');
      continue;
    }
    if (isUtf8) {
      var p = off;
      // u16 length (chars): 1 or 2 bytes, then u8 length (bytes): 1 or 2 bytes.
      if (b[p] & 0x80 != 0) {
        p += 2;
      } else {
        p += 1;
      }
      var len = b[p];
      if (len & 0x80 != 0) {
        len = ((len & 0x7F) << 8) | b[p + 1];
        p += 2;
      } else {
        p += 1;
      }
      final end = p + len > b.length ? b.length : p + len;
      out.add(
        utf8.decode(Uint8List.sublistView(b, p, end), allowMalformed: true),
      );
    } else {
      var len = _u16(b, off);
      var p = off + 2;
      if (len & 0x8000 != 0) {
        len = ((len & 0x7FFF) << 16) | _u16(b, p);
        p += 2;
      }
      final end = p + len * 2 > b.length ? b.length : p + len * 2;
      final units = <int>[];
      for (var k = p; k + 1 < end; k += 2) {
        units.add(_u16(b, k));
      }
      out.add(String.fromCharCodes(units));
    }
  }
  return out;
}

/// Returns null if [b] is not a binary XML document.
ApkManifestInfo? parseAxml(Uint8List b) {
  if (b.length < 8 || _u16(b, 0) != 0x0003) return null;
  var pool = <String>[];
  String? pkg;
  final perms = <String>[];
  var debuggable = false;
  var activities = 0;
  var services = 0;
  var p = _u16(b, 2);
  while (p + 8 <= b.length) {
    final type = _u16(b, p);
    final size = _u32(b, p + 4);
    if (size < 8 || p + size > b.length) break;
    if (type == 0x0001) {
      pool = _readStringPool(b, p);
    } else if (type == 0x0102 && size >= 36) {
      final body = p + 16;
      final nameIdx = _u32(b, body + 4);
      final attrStart = _u16(b, body + 8);
      final attrSize = _u16(b, body + 10);
      final attrCount = _u16(b, body + 12);
      final tag = nameIdx < pool.length ? pool[nameIdx] : '';
      String? attrValue(String wanted) {
        for (var i = 0; i < attrCount; i++) {
          final a = body + attrStart + i * attrSize;
          if (a + 20 > b.length) break;
          final an = _u32(b, a + 4);
          if (an >= pool.length || pool[an] != wanted) continue;
          final raw = _u32(b, a + 8);
          final dataType = b[a + 15];
          final data = _u32(b, a + 16);
          if (raw != 0xFFFFFFFF && raw < pool.length) return pool[raw];
          if (dataType == 0x03 && data < pool.length) return pool[data];
          if (dataType == 0x12) return data != 0 ? 'true' : 'false';
          return data.toString();
        }
        return null;
      }

      switch (tag) {
        case 'manifest':
          pkg = attrValue('package');
        case 'uses-permission' || 'uses-permission-sdk-23':
          final n = attrValue('name');
          if (n != null) perms.add(n);
        case 'application':
          debuggable = attrValue('debuggable') == 'true';
        case 'activity' || 'activity-alias':
          activities++;
        case 'service':
          services++;
      }
    }
    p += size;
  }
  if (pool.isEmpty) return null;
  return ApkManifestInfo(
    packageName: pkg,
    permissions: perms,
    debuggable: debuggable,
    activityCount: activities,
    serviceCount: services,
  );
}

const _risky = {
  'android.permission.SEND_SMS',
  'android.permission.READ_SMS',
  'android.permission.RECEIVE_SMS',
  'android.permission.BIND_ACCESSIBILITY_SERVICE',
  'android.permission.REQUEST_INSTALL_PACKAGES',
  'android.permission.SYSTEM_ALERT_WINDOW',
  'android.permission.BIND_DEVICE_ADMIN',
  'android.permission.READ_CALL_LOG',
};

List<Finding> apkFindings(ApkManifestInfo? info, {String? manifestPath}) {
  final out = <Finding>[];
  if (info == null) {
    out.add(
      Finding(
        id: 'apk.manifest_unreadable',
        severity: Severity.low,
        titleTr: 'Android bildirimi okunamadı',
        reasonTr: 'AndroidManifest.xml beklenen ikili biçimde değil.',
        evidence: Evidence(entryPath: manifestPath ?? 'AndroidManifest.xml'),
      ),
    );
    return out;
  }
  final hits = info.permissions.where(_risky.contains).toList();
  final sms = hits.any((p) => p.contains('SMS'));
  final a11y = hits.contains('android.permission.BIND_ACCESSIBILITY_SERVICE');
  final install = hits.contains('android.permission.REQUEST_INSTALL_PACKAGES');
  final overlay = hits.contains('android.permission.SYSTEM_ALERT_WINDOW');
  final combo = [sms, a11y, install, overlay].where((b) => b).length;
  final short = hits.map((p) => p.split('.').last).join(', ');
  if (combo >= 2) {
    out.add(
      Finding(
        id: 'apk.permission_combo',
        severity: Severity.high,
        titleTr: 'Tehlikeli izin birleşimi',
        reasonTr:
            'Uygulama şu izinleri birlikte istiyor: $short. Bu birleşim bankacılık truva atlarında sık görülür.',
        evidence: Evidence(
          entryPath: manifestPath ?? 'AndroidManifest.xml',
          bytesHex: short,
        ),
      ),
    );
  } else if (hits.isNotEmpty) {
    out.add(
      Finding(
        id: 'apk.risky_permission',
        severity: Severity.medium,
        titleTr: 'Hassas izin isteniyor',
        reasonTr: 'Uygulama şu izinleri istiyor: $short.',
        evidence: Evidence(
          entryPath: manifestPath ?? 'AndroidManifest.xml',
          bytesHex: short,
        ),
      ),
    );
  }
  return out;
}
