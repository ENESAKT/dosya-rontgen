// CHECK 2: Hidden name characters
// Looks at:      the file name only
// Function:      checkHiddenCharacters()
// Compares with: bidiNames and the zero-width / padding rules (at the bottom of this file)
// Caught when:   the name has a direction-control character, a zero-width character or a long run of spaces
library;

import '../../engine/verdict.dart';
import '../check.dart';

const Check hiddenCharactersCheck = Check(
  number: 2,
  titleTr: 'Görünmez ad karakterleri',
  group: CheckGroup.nameTricks,
  run: checkHiddenCharacters,
);

CheckResult checkHiddenCharacters(ScanContext ctx) {
  final name = ctx.displayName;
  final runes = name.runes.toList();
  final findings = <Finding>[];

  // 1. Direction-control characters (RLO turns "exe.rcs" into "scr.exe" on screen).
  final bidiAt = runes.indexWhere(bidiNames.containsKey);
  if (bidiAt >= 0) {
    final hasRlo = runes.contains(0x202E);
    findings.add(
      Finding(
        id: 'name.bidi',
        severity: hasRlo ? Severity.high : Severity.medium,
        titleTr: hasRlo
            ? 'Dosya adında yön değiştirme hilesi (RTLO)'
            : 'Dosya adında gizli yön karakteri',
        reasonTr:
            'Ad ekranda "${_howItLooks(name)}" gibi görünür ama gerçek adı "${_howItReads(name)}". Uzantıyı gizleyerek çalıştırılabilir dosyayı belge gibi gösterir.',
        evidence: Evidence(offset: bidiAt, bytesHex: _codePoint(runes[bidiAt])),
      ),
    );
  }

  // 2. Zero-width characters (cannot be seen at all).
  final zeroAt = runes.indexWhere(_isZeroWidth);
  if (zeroAt >= 0) {
    findings.add(
      Finding(
        id: 'name.zero_width',
        severity: Severity.medium,
        titleTr: 'Dosya adında görünmez karakter',
        reasonTr:
            'Adın içinde gözle görülmeyen bir karakter var (${_howItReads(String.fromCharCode(runes[zeroAt]))}); adı olduğundan farklı göstermek için kullanılır.',
        evidence: Evidence(offset: zeroAt, bytesHex: _codePoint(runes[zeroAt])),
      ),
    );
  }

  // 3. Padding: 20 or more space-like characters in a row, or a name longer than 100 characters.
  var run = 0, runStart = 0, longestRun = 0, longestStart = 0;
  for (var i = 0; i < runes.length; i++) {
    if (!_isSpaceLike(runes[i])) {
      run = 0;
      continue;
    }
    if (run == 0) runStart = i;
    run++;
    if (run > longestRun) {
      longestRun = run;
      longestStart = runStart;
    }
  }
  if (longestRun >= 20 || runes.length > 100) {
    findings.add(
      Finding(
        id: 'name.padding',
        severity: Severity.medium,
        titleTr: 'Ad boşluklarla uzatılmış',
        reasonTr: longestRun >= 20
            ? 'Uzantıdan önce $longestRun ardışık boşluk var; gerçek uzantı ekranda kesilip gizlenebilir.'
            : 'Dosya adı ${runes.length} karakter; gerçek uzantı ekranda kesilip gizlenebilir.',
        evidence: Evidence(offset: longestRun >= 20 ? longestStart : 0),
      ),
    );
  }

  return fromFindings(
    hiddenCharactersCheck,
    findings,
    passedWhyTr:
        'Adda yön değiştiren, görünmez ya da aşırı boşluk karakteri yok.',
    foundTr: findings.any((f) => f.id == 'name.bidi')
        ? 'Ad ekranda "${_howItLooks(name)}" gibi görünüyor, gerçekte ise "${_howItReads(name)}".'
        : 'Adın gerçek hali "${_howItReads(name)}"; ekranda gördüğünle aynı olmayabilir.',
    adviceTr: 'açma, kaynağı tanımıyorsan sil.',
  );
}

/// The name written out so hidden characters become visible: "March 25 [RLO]xcod.scr".
String _howItReads(String name) {
  final sb = StringBuffer();
  for (final c in name.runes) {
    if (bidiNames.containsKey(c)) {
      sb.write('[${bidiNames[c]}]');
    } else if (_isZeroWidth(c)) {
      sb.write('[${_codePoint(c)}]');
    } else {
      sb.write(String.fromCharCode(c));
    }
  }
  return sb.toString();
}

/// How a screen draws the name: the text after the last RLO is shown reversed.
String _howItLooks(String name) {
  final i = name.lastIndexOf('\u202E');
  if (i < 0) return name;
  final bidi = RegExp(r'[\u202A-\u202E\u2066-\u2069]');
  final tail = name.substring(i + 1).replaceAll(bidi, '');
  final reversed = String.fromCharCodes(tail.runes.toList().reversed);
  return name.substring(0, i).replaceAll(bidi, '') + reversed;
}

String _codePoint(int c) =>
    'U+${c.toRadixString(16).toUpperCase().padLeft(4, '0')}';

// ---- Rules this check compares against ----

/// Direction-control characters. RLO (U+202E) reverses the text after it.
const bidiNames = <int, String>{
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

/// Zero-width characters: they cannot be seen at all.
bool _isZeroWidth(int c) => (c >= 0x200B && c <= 0x200F) || c == 0xFEFF;

/// Characters that look like a space.
bool _isSpaceLike(int c) =>
    c == 0x20 ||
    c == 0xA0 ||
    c == 0x3164 ||
    c == 0x3000 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2800;
