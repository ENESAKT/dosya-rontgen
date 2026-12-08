/// HTML / SVG smuggling heuristics (MITRE T1027.006): a payload assembled from a
/// Blob/base64 and saved through a `download` link.
library;

import 'dart:convert';

import 'source.dart';
import 'verdict.dart';

const int _maxSniff = 2 * 1024 * 1024;

/// Check 11: active content in HTML / SVG (smuggling, scripts, hidden redirects).
List<Finding> checkHtml(FileSource src, {required bool isSvg}) {
  final bytes = src.read(0, _maxSniff);
  final text = utf8.decode(bytes, allowMalformed: true);
  final low = text.toLowerCase();
  final out = <Finding>[];

  int at(String needle) => low.indexOf(needle);
  Evidence ev(int off, String needle) =>
      Evidence(offset: off < 0 ? 0 : off, bytesHex: needle);

  final blob = at('new blob(');
  final objUrl = at('createobjecturl');
  final msSave = at('mssaveblob');
  final download = RegExp(
    r'''\.download\s*=|setattribute\(\s*['"]download['"]|\bdownload\s*=\s*['"]''',
  ).firstMatch(low);
  final atobAt = at('atob(');
  final b64 = RegExp(r'[A-Za-z0-9+/]{200,}={0,2}').firstMatch(text);
  final dataUri = at('data:application/octet-stream;base64');
  final assembling = blob >= 0 || objUrl >= 0 || msSave >= 0;
  final encoded = atobAt >= 0 || b64 != null || dataUri >= 0;

  if (assembling && download != null && encoded) {
    final first = [
      blob,
      objUrl,
      msSave,
    ].where((v) => v >= 0).reduce((a, b) => a < b ? a : b);
    out.add(
      Finding(
        id: 'html.smuggling',
        severity: Severity.high,
        titleTr: 'HTML kaçakçılığı (HTML smuggling) belirtisi',
        reasonTr: 'Sayfa, içindeki kodlanmış veriden bir dosya üretip tarayıcıya otomatik indirtiyor. Zararlı dosyalar bu yolla e-posta filtrelerini aşar.',
        evidence: ev(first, 'Blob + download + base64'),
      ),
    );
  } else if (assembling && download != null) {
    out.add(
      Finding(
        id: 'html.blob_download',
        severity: Severity.medium,
        titleTr: 'Sayfa kendi içinden dosya indiriyor',
        reasonTr: 'Sayfa bir Blob oluşturup indirme bağlantısıyla kaydediyor.',
        evidence: ev(blob >= 0 ? blob : objUrl, 'Blob + download'),
      ),
    );
  }
  if (dataUri >= 0 && !(assembling && download != null && encoded)) {
    out.add(
      Finding(
        id: 'html.data_uri',
        severity: Severity.medium,
        titleTr: 'Gömülü ikili veri adresi',
        reasonTr: 'Sayfa "data:application/octet-stream;base64" biçiminde gömülü bir dosya taşıyor.',
        evidence: ev(dataUri, 'data:application/octet-stream'),
      ),
    );
  }
  if (isSvg || low.contains('<svg')) {
    final script = at('<script');
    final onload = RegExp(r'<svg[^>]*\sonload\s*=').firstMatch(low);
    if (script >= 0 || onload != null) {
      out.add(
        Finding(
          id: 'svg.script',
          severity: Severity.medium,
          titleTr: 'SVG görseli kod içeriyor',
          reasonTr: 'Bir görsel dosyasının kod çalıştırması beklenmez; tarayıcıda açılınca betik çalışabilir.',
          evidence: ev(
            script >= 0 ? script : onload!.start,
            '<script / onload',
          ),
        ),
      );
    }
  }
  final iframe = at('<iframe');
  if (iframe >= 0) {
    out.add(
      Finding(
        id: 'html.iframe',
        severity: Severity.low,
        titleTr: 'Gömülü çerçeve (iframe)',
        reasonTr: 'Sayfa başka bir adresten içerik yüklüyor.',
        evidence: ev(iframe, '<iframe'),
      ),
    );
  }
  final refresh = RegExp(r'''<meta[^>]+http-equiv\s*=\s*['"]?refresh''')
      .firstMatch(low);
  if (refresh != null) {
    out.add(
      Finding(
        id: 'html.meta_refresh',
        severity: Severity.low,
        titleTr: 'Otomatik yönlendirme',
        reasonTr: 'Sayfa açılır açılmaz başka bir adrese yönlendirebilir.',
        evidence: ev(refresh.start, 'meta refresh'),
      ),
    );
  }
  final obf = RegExp(r'eval\(|unescape\(|string\.fromcharcode')
      .allMatches(low)
      .length;
  if (obf >= 3) {
    out.add(
      Finding(
        id: 'html.obfuscation',
        severity: Severity.medium,
        titleTr: 'Karıştırılmış betik belirtileri',
        reasonTr:
            'eval / unescape / fromCharCode çağrıları sık geçiyor ($obf kez); kodu gizlemek için kullanılan yöntemler.',
        evidence: ev(low.indexOf('eval('), 'eval/unescape/fromCharCode'),
      ),
    );
  }
  return out;
}
