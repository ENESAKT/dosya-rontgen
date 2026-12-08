// CHECK 10: PDF actions
// Looks at:      PDF files only (the first 16 MB, read in 1 MB pieces)
// Function:      checkPdfActions()
// Compares with: pdfKeywords (at the bottom of this file)
// Caught when:   the PDF has JavaScript, an open action, a launch action or an embedded file
library;

import '../../engine/source.dart';
import '../../engine/verdict.dart';
import '../check.dart';

const Check pdfActionsCheck = Check(
  number: 10,
  titleTr: "PDF'de JavaScript ve eylemler",
  group: CheckGroup.documentContent,
  run: checkPdfActions,
);

CheckResult checkPdfActions(ScanContext ctx) {
  // Only PDF documents can have PDF actions.
  if (ctx.realType != 'pdf') {
    return notNeeded(
      pdfActionsCheck,
      ctx.extension == 'pdf'
          ? 'Adı PDF ama içi PDF değil (3. kontrol). İçi PDF olmayan dosyada PDF eylemi olamaz.'
          : 'PDF eylemleri yalnızca PDF belgelerinde olur. Bu dosya PDF değil.',
    );
  }
  final findings = scanPdf(ctx.src);
  return fromFindings(
    pdfActionsCheck,
    findings,
    passedWhyTr: 'PDF içinde JavaScript ya da otomatik çalışan eylem yok.',
    foundTr: 'PDF içinde belgeyi açınca çalışabilecek eylemler (JavaScript, açılış eylemi, program başlatma ya da gömülü dosya) bulundu.',
    adviceTr:
        'belgeyi açmadan önce göndereni doğrula; beklemiyorsan açma ve sil.',
  );
}

/// Reads the PDF as plain bytes and looks for "/Name" words (like /JavaScript).
/// Names written as "#xx" codes (for example /J#61vaScript) are decoded first.
List<Finding> scanPdf(FileSource src) {
  // name -> where it was first seen
  final firstSeen = <String, int>{};
  String? hidden; // first name that was written with #xx codes
  final limit = src.length < pdfMaxScan ? src.length : pdfMaxScan;

  for (var pos = 0; pos < limit; pos += pdfChunk) {
    // read a little extra so a name cut at the piece end is still whole
    final buf = src.read(pos, pdfChunk + 256);
    final ownEnd = (pos + pdfChunk > limit) ? buf.length : pdfChunk;
    for (var i = 0; i < ownEnd; i++) {
      if (buf[i] != 0x2F) continue; // 0x2F is "/"
      // collect the name after the slash
      var j = i + 1;
      final name = StringBuffer();
      var coded = false;
      while (j < buf.length && !_isDelimiter(buf[j])) {
        final isCode =
            buf[j] == 0x23 && // "#"
            j + 2 < buf.length &&
            _hexValue(buf[j + 1]) >= 0 &&
            _hexValue(buf[j + 2]) >= 0;
        if (isCode) {
          name.writeCharCode(
            _hexValue(buf[j + 1]) * 16 + _hexValue(buf[j + 2]),
          );
          coded = true;
          j += 3;
        } else {
          name.writeCharCode(buf[j]);
          j++;
        }
      }
      final n = name.toString();
      if (!pdfKeywords.contains(n)) continue;
      firstSeen.putIfAbsent(n, () => pos + i);
      if (coded) hidden ??= n;
      i = j - 1;
    }
  }

  final out = <Finding>[];
  Evidence where(String n) => Evidence(offset: firstSeen[n]!, bytesHex: '/$n');

  final js = firstSeen.containsKey('JavaScript')
      ? 'JavaScript'
      : (firstSeen.containsKey('JS') ? 'JS' : null);
  final auto = firstSeen.containsKey('OpenAction')
      ? 'OpenAction'
      : (firstSeen.containsKey('AA') ? 'AA' : null);

  if (js != null) {
    out.add(
      Finding(
        id: 'pdf.javascript',
        severity: Severity.high,
        titleTr: auto != null
            ? 'PDF açılır açılmaz kod çalıştırıyor'
            : 'PDF içinde JavaScript var',
        reasonTr: auto != null
            ? 'Belge, açılış eylemi (/$auto) ile JavaScript (/$js) birleştiriyor; kötü amaçlı PDF\'lerde en tipik düzen.'
            : 'Belgede JavaScript (/$js) bulundu. Sıradan belgelerde nadirdir.',
        evidence: where(js),
      ),
    );
  }
  if (auto != null && js == null) {
    out.add(
      Finding(
        id: 'pdf.auto_action',
        severity: Severity.medium,
        titleTr: 'PDF kendiliğinden eylem başlatıyor',
        reasonTr: 'Belge açılırken otomatik bir eylem (/$auto) tanımlı.',
        evidence: where(auto),
      ),
    );
  }
  if (firstSeen.containsKey('Launch')) {
    out.add(
      Finding(
        id: 'pdf.launch',
        severity: Severity.high,
        titleTr: 'PDF başka bir program başlatabilir',
        reasonTr: '/Launch eylemi belge içinden harici program ya da dosya açmaya çalışır.',
        evidence: where('Launch'),
      ),
    );
  }
  if (firstSeen.containsKey('EmbeddedFile')) {
    out.add(
      Finding(
        id: 'pdf.embedded_file',
        severity: Severity.medium,
        titleTr: 'PDF içine dosya gömülü',
        reasonTr: 'Belgenin içinde başka bir dosya taşınıyor (/EmbeddedFile).',
        evidence: where('EmbeddedFile'),
      ),
    );
  }
  if (hidden != null) {
    out.add(
      Finding(
        id: 'pdf.obfuscated_name',
        severity: Severity.medium,
        titleTr: 'PDF anahtar kelimeleri gizlenmiş',
        reasonTr:
            '/$hidden adı #xx kodlamasıyla yazılmış; tarayıcıları atlatmak için kullanılan bir gizleme yöntemi.',
        evidence: where(hidden),
      ),
    );
  }
  if (firstSeen.containsKey('URI')) {
    out.add(
      Finding(
        id: 'pdf.uri',
        severity: Severity.low,
        titleTr: 'PDF içinde web bağlantısı eylemi',
        reasonTr: 'Belge bir web adresine yönlendirebilir (/URI). Çoğu zaman zararsızdır; adresi tıklamadan önce kontrol edin.',
        evidence: where('URI'),
      ),
    );
  }
  return out;
}

// A name ends at a space, a bracket, a slash or a percent sign.
bool _isDelimiter(int c) =>
    c <= 0x20 ||
    c == 0x28 || // (
    c == 0x29 || // )
    c == 0x3C || // <
    c == 0x3E || // >
    c == 0x5B || // [
    c == 0x5D || // ]
    c == 0x7B || // {
    c == 0x7D || // }
    c == 0x2F || // /
    c == 0x25; // %

// Value of one hex digit, or -1 when it is not one.
int _hexValue(int c) {
  if (c >= 0x30 && c <= 0x39) return c - 0x30;
  if (c >= 0x41 && c <= 0x46) return c - 0x41 + 10;
  if (c >= 0x61 && c <= 0x66) return c - 0x61 + 10;
  return -1;
}

// ---- Rules this check compares against ----

/// The only PDF words this check cares about.
const Set<String> pdfKeywords = {
  'JavaScript', // JavaScript code
  'JS', // short name for JavaScript
  'OpenAction', // runs when the PDF opens
  'AA', // "additional actions", run on events
  'Launch', // starts another program
  'EmbeddedFile', // a file hidden inside the PDF
  'URI', // a web link action
};

/// Read the PDF in pieces of 1 MB.
const int pdfChunk = 1 << 20;

/// Stop after the first 16 MB.
const int pdfMaxScan = 16 << 20;
