// CHECK 11: HTML / SVG active content
// Looks at:      web pages (HTML) and SVG pictures only (the first 2 MB as text)
// Function:      checkHtmlSvgContent()
// Compares with: the patterns at the bottom of this file (smuggling, iframe, refresh, scripts)
// Caught when:   the page builds a file from hidden data and downloads it ("HTML smuggling")
library;

import 'dart:convert';

import '../../engine/verdict.dart';
import '../check.dart';

const Check htmlSvgContentCheck = Check(
  number: 11,
  titleTr: 'HTML / SVG etkin içerik',
  group: CheckGroup.documentContent,
  run: checkHtmlSvgContent,
);

CheckResult checkHtmlSvgContent(ScanContext ctx) {
  // Only web pages and SVG pictures can carry page scripts.
  if (ctx.realType != 'html' && ctx.realType != 'svg') {
    return notNeeded(
      htmlSvgContentCheck,
      'Bu kontrol yalnızca web sayfaları (HTML) ve SVG resimleri içindir. Bu dosya onlardan biri değil.',
    );
  }

  // Read the start of the file as text; search in lower case.
  final text = utf8.decode(ctx.src.read(0, htmlMaxBytes), allowMalformed: true);
  final low = text.toLowerCase();
  final findings = <Finding>[];

  // Where a word is (-1 when it is not there).
  int at(String word) => low.indexOf(word);
  Evidence proof(int offset, String what) =>
      Evidence(offset: offset < 0 ? 0 : offset, bytesHex: what);

  // The three parts of "HTML smuggling": build a file, download it, hide the data.
  final blob = at('new blob(');
  final objectUrl = at('createobjecturl');
  final msSave = at('mssaveblob');
  final building = blob >= 0 || objectUrl >= 0 || msSave >= 0;
  final download = downloadPattern.firstMatch(low);
  final dataUri = at(binaryDataUri);
  final encoded = at('atob(') >= 0 || longBase64.hasMatch(text) || dataUri >= 0;
  final smuggling = building && download != null && encoded;

  if (smuggling) {
    final first = [blob, objectUrl, msSave].where((v) => v >= 0).reduce(_min);
    findings.add(
      Finding(
        id: 'html.smuggling',
        severity: Severity.high,
        titleTr: 'HTML kaçakçılığı (HTML smuggling) belirtisi',
        reasonTr: 'Sayfa, içindeki kodlanmış veriden bir dosya üretip tarayıcıya otomatik indirtiyor. Zararlı dosyalar bu yolla e-posta filtrelerini aşar.',
        evidence: proof(first, 'Blob + download + base64'),
      ),
    );
  } else if (building && download != null) {
    findings.add(
      Finding(
        id: 'html.blob_download',
        severity: Severity.medium,
        titleTr: 'Sayfa kendi içinden dosya indiriyor',
        reasonTr: 'Sayfa bir Blob oluşturup indirme bağlantısıyla kaydediyor.',
        evidence: proof(blob >= 0 ? blob : objectUrl, 'Blob + download'),
      ),
    );
  }

  // A file carried inside the page as a "data:" address.
  if (dataUri >= 0 && !smuggling) {
    findings.add(
      Finding(
        id: 'html.data_uri',
        severity: Severity.medium,
        titleTr: 'Gömülü ikili veri adresi',
        reasonTr: 'Sayfa "data:application/octet-stream;base64" biçiminde gömülü bir dosya taşıyor.',
        evidence: proof(dataUri, 'data:application/octet-stream'),
      ),
    );
  }

  // A script inside a picture.
  if (ctx.realType == 'svg' || low.contains('<svg')) {
    final script = at('<script');
    final onload = svgOnload.firstMatch(low);
    if (script >= 0 || onload != null) {
      findings.add(
        Finding(
          id: 'svg.script',
          severity: Severity.medium,
          titleTr: 'SVG görseli kod içeriyor',
          reasonTr: 'Bir görsel dosyasının kod çalıştırması beklenmez; tarayıcıda açılınca betik çalışabilir.',
          evidence: proof(
            script >= 0 ? script : onload!.start,
            '<script / onload',
          ),
        ),
      );
    }
  }

  // A frame that loads another address.
  final iframe = at('<iframe');
  if (iframe >= 0) {
    findings.add(
      Finding(
        id: 'html.iframe',
        severity: Severity.low,
        titleTr: 'Gömülü çerçeve (iframe)',
        reasonTr: 'Sayfa başka bir adresten içerik yüklüyor.',
        evidence: proof(iframe, '<iframe'),
      ),
    );
  }

  // Automatic jump to another address.
  final refresh = metaRefresh.firstMatch(low);
  if (refresh != null) {
    findings.add(
      Finding(
        id: 'html.meta_refresh',
        severity: Severity.low,
        titleTr: 'Otomatik yönlendirme',
        reasonTr: 'Sayfa açılır açılmaz başka bir adrese yönlendirebilir.',
        evidence: proof(refresh.start, 'meta refresh'),
      ),
    );
  }

  // Scrambled code: many eval / unescape / fromCharCode calls.
  final scrambled = scrambleCalls.allMatches(low).length;
  if (scrambled >= scrambleLimit) {
    findings.add(
      Finding(
        id: 'html.obfuscation',
        severity: Severity.medium,
        titleTr: 'Karıştırılmış betik belirtileri',
        reasonTr:
            'eval / unescape / fromCharCode çağrıları sık geçiyor ($scrambled kez); kodu gizlemek için kullanılan yöntemler.',
        evidence: proof(at('eval('), 'eval/unescape/fromCharCode'),
      ),
    );
  }

  return fromFindings(
    htmlSvgContentCheck,
    findings,
    passedWhyTr: 'Sayfada dosya kaçırma, gizli kod ya da yönlendirme izi yok.',
    foundTr: 'Bu sayfa ya da resim, açılınca kendi kendine çalışabilen kod ya da gizli veri taşıyor.',
    adviceTr:
        'tarayıcıda açma; göndereni doğrulamadan dosyayı silmek daha iyi.',
  );
}

int _min(int a, int b) => a < b ? a : b;

// ---- Rules this check compares against ----

/// Only the first 2 MB are read.
const int htmlMaxBytes = 2 * 1024 * 1024;

/// A download link: ".download =", setAttribute("download") or download="name".
final RegExp downloadPattern = RegExp(
  r'''\.download\s*=|setattribute\(\s*['"]download['"]|\bdownload\s*=\s*['"]''',
);

/// 200 or more base64 characters in a row (a hidden file).
final RegExp longBase64 = RegExp(r'[A-Za-z0-9+/]{200,}={0,2}');

/// A file written straight into the page address.
const String binaryDataUri = 'data:application/octet-stream;base64';

/// A script that starts by itself inside an SVG tag.
final RegExp svgOnload = RegExp(r'<svg[^>]*\sonload\s*=');

/// "<meta http-equiv=refresh>" jumps to another page.
final RegExp metaRefresh = RegExp(
  r'''<meta[^>]+http-equiv\s*=\s*['"]?refresh''',
);

/// Calls that scramble code.
final RegExp scrambleCalls = RegExp(r'eval\(|unescape\(|string\.fromcharcode');

/// This many scramble calls (or more) is reported.
const int scrambleLimit = 3;
