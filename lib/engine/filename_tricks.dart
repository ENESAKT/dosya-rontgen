/// File name tricks: RTLO, double extension, whitespace padding.
library;

import 'verdict.dart';
import 'zip_listing.dart' show docExts, execExts;

const _bidiNames = <int, String>{
  0x202A: 'LRE',
  0x202B: 'RLE',
  0x202C: 'PDF',
  0x202D: 'LRO',
  0x202E: 'RLO',
  0x2066: 'LRI',
  0x2067: 'RLI',
  0x2068: 'FSI',
  0x2069: 'PDI',
};

bool _isZeroWidth(int c) => (c >= 0x200B && c <= 0x200F) || c == 0xFEFF;

bool _isPadding(int c) =>
    c == 0x20 ||
    c == 0xA0 ||
    c == 0x3164 ||
    c == 0x3000 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2800;

/// Shows control characters as visible markers, e.g. `March 25 [RLO]xcod.scr`.
String revealName(String name) {
  final sb = StringBuffer();
  for (final c in name.runes) {
    final label = _bidiNames[c];
    if (label != null) {
      sb.write('[$label]');
    } else if (_isZeroWidth(c)) {
      sb.write('[U+${c.toRadixString(16).toUpperCase().padLeft(4, '0')}]');
    } else {
      sb.write(String.fromCharCode(c));
    }
  }
  return sb.toString();
}

/// Approximates how a bidi-aware UI would draw the name when an RLO is present:
/// the text after the last U+202E is shown reversed.
String visualName(String name) {
  final i = name.lastIndexOf('\u202E');
  if (i < 0) return name;
  final tail = name
      .substring(i + 1)
      .replaceAll(RegExp(r'[\u202A-\u202E\u2066-\u2069]'), '');
  final reversed = String.fromCharCodes(tail.runes.toList().reversed);
  return name
          .substring(0, i)
          .replaceAll(RegExp(r'[\u202A-\u202E\u2066-\u2069]'), '') +
      reversed;
}

List<Finding> filenameFindings(String name) {
  final out = <Finding>[];
  final runes = name.runes.toList();

  final bidiAt = runes.indexWhere(_bidiNames.containsKey);
  if (bidiAt >= 0) {
    final rlo = runes.contains(0x202E);
    out.add(
      Finding(
        id: 'name.bidi',
        severity: rlo ? Severity.high : Severity.medium,
        titleTr: rlo
            ? 'Dosya adında yön değiştirme hilesi (RTLO)'
            : 'Dosya adında gizli yön karakteri',
        reasonTr:
            'Ad ekranda "${visualName(name)}" gibi görünür ama gerçek adı "${revealName(name)}". Uzantıyı gizleyerek çalıştırılabilir dosyayı belge gibi gösterir.',
        evidence: Evidence(
          offset: bidiAt,
          bytesHex: 'U+${runes[bidiAt].toRadixString(16).toUpperCase()}',
        ),
      ),
    );
  }
  final zw = runes.indexWhere(_isZeroWidth);
  if (zw >= 0) {
    out.add(
      Finding(
        id: 'name.zero_width',
        severity: Severity.medium,
        titleTr: 'Dosya adında görünmez karakter',
        reasonTr:
            'Adın içinde gözle görülmeyen bir karakter var (${revealName(String.fromCharCode(runes[zw]))}); adı olduğundan farklı göstermek için kullanılır.',
        evidence: Evidence(
          offset: zw,
          bytesHex: 'U+${runes[zw].toRadixString(16).toUpperCase()}',
        ),
      ),
    );
  }

  final clean = String.fromCharCodes(
    runes.where((c) => !_bidiNames.containsKey(c) && !_isZeroWidth(c)),
  );
  final parts = clean.toLowerCase().split('.');
  if (parts.length >= 3 &&
      docExts.contains(parts[parts.length - 2].trim()) &&
      execExts.contains(parts.last.trim())) {
    out.add(
      Finding(
        id: 'name.double_ext',
        severity: Severity.high,
        titleTr: 'Çift uzantı',
        reasonTr:
            '"$name" belge uzantısı (.${parts[parts.length - 2].trim()}) ile başlayıp çalıştırılabilir uzantıyla (.${parts.last.trim()}) bitiyor.',
        evidence: Evidence(
          offset: clean.toLowerCase().lastIndexOf(
            '.${parts[parts.length - 2]}',
          ),
          bytesHex: name,
        ),
      ),
    );
  }

  var run = 0;
  var padAt = -1;
  var best = 0;
  for (var i = 0; i < runes.length; i++) {
    if (_isPadding(runes[i])) {
      if (run == 0) padAt = i;
      run++;
      if (run > best) best = run;
    } else {
      run = 0;
    }
  }
  if (best >= 20 || runes.length > 100) {
    out.add(
      Finding(
        id: 'name.padding',
        severity: Severity.medium,
        titleTr: 'Ad boşluklarla uzatılmış',
        reasonTr: best >= 20
            ? 'Uzantıdan önce $best ardışık boşluk var; gerçek uzantı ekranda kesilip gizlenebilir.'
            : 'Dosya adı ${runes.length} karakter; gerçek uzantı ekranda kesilip gizlenebilir.',
        evidence: Evidence(offset: padAt < 0 ? 0 : padAt),
      ),
    );
  }
  return out;
}
