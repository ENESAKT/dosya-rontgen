/// Checks on the file NAME (not the content): double extension and invisible characters.
library;

import 'verdict.dart';

// ---------------------------------------------------------------- extensions

/// Extensions that look like harmless documents.
const docExts = {
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', //
  'jpg', 'jpeg', 'png', 'gif', 'txt', 'rtf', 'mp3', 'mp4', 'zip',
};

/// Extensions that run code when opened.
const execExts = {
  'exe', 'scr', 'bat', 'cmd', 'js', 'jse', 'vbs', 'vbe', 'wsf', 'lnk', //
  'apk', 'msi', 'jar', 'hta', 'ps1', 'com', 'pif', 'cpl', 'dll', 'sh',
};

/// Last extension in lower case: "a.b.PDF" -> "pdf". Empty when there is none.
String extOf(String name) {
  final base = name.split(RegExp(r'[\\/]')).last;
  final i = base.lastIndexOf('.');
  return i < 0 ? '' : base.substring(i + 1).toLowerCase();
}

// ---------------------------------------------------------------- invisible characters

/// Bidi (text direction) control characters. RLO (U+202E) reverses the text after it.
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

/// Characters with zero width: they cannot be seen at all.
bool _isZeroWidth(int c) => (c >= 0x200B && c <= 0x200F) || c == 0xFEFF;

/// Characters that look like a space.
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

/// Approximates how a bidi-aware screen draws the name when an RLO is present:
/// the text after the last U+202E is shown reversed.
String visualName(String name) {
  final i = name.lastIndexOf('\u202E');
  if (i < 0) return name;
  final bidi = RegExp(r'[\u202A-\u202E\u2066-\u2069]');
  final tail = name.substring(i + 1).replaceAll(bidi, '');
  final reversed = String.fromCharCodes(tail.runes.toList().reversed);
  return name.substring(0, i).replaceAll(bidi, '') + reversed;
}

/// Check 3: invisible name characters: bidi control (`name.bidi`),
/// zero-width (`name.zero_width`) and long runs of spaces (`name.padding`).
List<Finding> checkInvisibleNameChars(String name) {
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

  final zeroAt = runes.indexWhere(_isZeroWidth);
  if (zeroAt >= 0) {
    out.add(
      Finding(
        id: 'name.zero_width',
        severity: Severity.medium,
        titleTr: 'Dosya adında görünmez karakter',
        reasonTr:
            'Adın içinde gözle görülmeyen bir karakter var (${revealName(String.fromCharCode(runes[zeroAt]))}); adı olduğundan farklı göstermek için kullanılır.',
        evidence: Evidence(
          offset: zeroAt,
          bytesHex: 'U+${runes[zeroAt].toRadixString(16).toUpperCase()}',
        ),
      ),
    );
  }

  // Padding: 20 or more spaces in a row, or a name longer than 100 characters.
  var run = 0;
  var runStart = 0;
  var longestRun = 0;
  var longestStart = 0;
  for (var i = 0; i < runes.length; i++) {
    if (!_isPadding(runes[i])) {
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
    out.add(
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
  return out;
}

// ---------------------------------------------------------------- double extension

/// Name without the invisible bidi / zero-width characters, in lower case.
String _cleanName(String name) => String.fromCharCodes(
  name.runes.where((c) => !_bidiNames.containsKey(c) && !_isZeroWidth(c)),
).toLowerCase();

/// For "invoice.pdf.exe" returns the two parts ("pdf", "exe"); null when the name
/// is not "document extension + program extension".
({String doc, String exec})? _doubleExtensionOf(String name) {
  final base = _cleanName(name).split(RegExp(r'[\\/]')).last;
  final parts = base.split('.');
  if (parts.length < 3) return null;
  final doc = parts[parts.length - 2].trim();
  final exec = parts.last.trim();
  if (docExts.contains(doc) && execExts.contains(exec)) {
    return (doc: doc, exec: exec);
  }
  return null;
}

bool isDoubleExtension(String name) => _doubleExtensionOf(name) != null;

/// Check 2: double extension, e.g. "invoice.pdf.exe".
List<Finding> checkDoubleExtension(String name) {
  final parts = _doubleExtensionOf(name);
  if (parts == null) return [];
  return [
    Finding(
      id: 'name.double_ext',
      severity: Severity.high,
      titleTr: 'Çift uzantı',
      reasonTr:
          '"$name" belge uzantısı (.${parts.doc}) ile başlayıp çalıştırılabilir uzantıyla (.${parts.exec}) bitiyor.',
      evidence: Evidence(
        offset: _cleanName(name).lastIndexOf('.${parts.doc}'),
        bytesHex: name,
      ),
    ),
  ];
}
