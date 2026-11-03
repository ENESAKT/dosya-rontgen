/// PDF keyword scanner in the style of pdfid: finds /Name tokens, decodes `#xx`
/// obfuscation and records first offsets. The PDF is never rendered or parsed as a document.
library;

import 'source.dart';
import 'verdict.dart';

class PdfToken {
  PdfToken(this.name, this.firstOffset, {this.obfuscated = false});
  final String name;
  final int firstOffset;
  bool obfuscated;
  int count = 1;
}

const _interesting = {
  'JavaScript',
  'JS',
  'OpenAction',
  'AA',
  'Launch',
  'EmbeddedFile',
  'URI',
  'ObjStm',
  'Encrypt',
  'RichMedia',
  'XFA',
  'JBIG2Decode',
  'AcroForm',
};

bool _isDelim(int c) =>
    c <= 0x20 ||
    c == 0x28 ||
    c == 0x29 ||
    c == 0x3C ||
    c == 0x3E ||
    c == 0x5B ||
    c == 0x5D ||
    c == 0x7B ||
    c == 0x7D ||
    c == 0x2F ||
    c == 0x25;

int _hex(int c) {
  if (c >= 0x30 && c <= 0x39) return c - 0x30;
  if (c >= 0x41 && c <= 0x46) return c - 0x41 + 10;
  if (c >= 0x61 && c <= 0x66) return c - 0x61 + 10;
  return -1;
}

const int _chunk = 1 << 20;
const int _maxScan = 16 << 20;

/// Scans up to 16 MB in 1 MB windows (256-byte overlap) and returns the interesting tokens.
Map<String, PdfToken> scanPdf(FileSource src) {
  final found = <String, PdfToken>{};
  final limit = src.length < _maxScan ? src.length : _maxScan;
  for (var pos = 0; pos < limit; pos += _chunk) {
    final buf = src.read(pos, _chunk + 256);
    final ownEnd = (pos + _chunk > limit) ? buf.length : _chunk;
    for (var i = 0; i < ownEnd; i++) {
      if (buf[i] != 0x2F) continue; // '/'
      var j = i + 1;
      final name = StringBuffer();
      var obf = false;
      while (j < buf.length && !_isDelim(buf[j])) {
        final c = buf[j];
        if (c == 0x23 &&
            j + 2 < buf.length &&
            _hex(buf[j + 1]) >= 0 &&
            _hex(buf[j + 2]) >= 0) {
          name.writeCharCode(_hex(buf[j + 1]) * 16 + _hex(buf[j + 2]));
          obf = true;
          j += 3;
        } else {
          name.writeCharCode(c);
          j++;
        }
      }
      final n = name.toString();
      if (!_interesting.contains(n)) continue;
      final existing = found[n];
      if (existing == null) {
        found[n] = PdfToken(n, pos + i, obfuscated: obf);
      } else {
        existing.count++;
        existing.obfuscated = existing.obfuscated || obf;
      }
      i = j - 1;
    }
  }
  return found;
}

List<Finding> pdfFindings(FileSource src) {
  final t = scanPdf(src);
  final out = <Finding>[];
  Evidence ev(PdfToken k) =>
      Evidence(offset: k.firstOffset, bytesHex: '/${k.name}');
  final js = t['JavaScript'] ?? t['JS'];
  final auto = t['OpenAction'] ?? t['AA'];
  if (js != null) {
    out.add(
      Finding(
        id: 'pdf.javascript',
        severity: Severity.high,
        titleTr: auto != null
            ? 'PDF açılır açılmaz kod çalıştırıyor'
            : 'PDF içinde JavaScript var',
        reasonTr: auto != null
            ? 'Belge, açılış eylemi (/${auto.name}) ile JavaScript (/${js.name}) birleştiriyor; kötü amaçlı PDF\'lerde en tipik düzen.'
            : 'Belgede JavaScript (/${js.name}) bulundu. Sıradan belgelerde nadirdir.',
        evidence: ev(js),
      ),
    );
  }
  if (auto != null && js == null) {
    out.add(
      Finding(
        id: 'pdf.auto_action',
        severity: Severity.medium,
        titleTr: 'PDF kendiliğinden eylem başlatıyor',
        reasonTr: 'Belge açılırken otomatik bir eylem (/${auto.name}) tanımlı.',
        evidence: ev(auto),
      ),
    );
  }
  final launch = t['Launch'];
  if (launch != null) {
    out.add(
      Finding(
        id: 'pdf.launch',
        severity: Severity.high,
        titleTr: 'PDF başka bir program başlatabilir',
        reasonTr: '/Launch eylemi belge içinden harici program ya da dosya açmaya çalışır.',
        evidence: ev(launch),
      ),
    );
  }
  final emb = t['EmbeddedFile'];
  if (emb != null) {
    out.add(
      Finding(
        id: 'pdf.embedded_file',
        severity: Severity.medium,
        titleTr: 'PDF içine dosya gömülü',
        reasonTr: 'Belgenin içinde başka bir dosya taşınıyor (/EmbeddedFile).',
        evidence: ev(emb),
      ),
    );
  }
  final obf = t.values.where((k) => k.obfuscated).toList();
  if (obf.isNotEmpty) {
    out.add(
      Finding(
        id: 'pdf.obfuscated_name',
        severity: Severity.medium,
        titleTr: 'PDF anahtar kelimeleri gizlenmiş',
        reasonTr:
            '/${obf.first.name} adı #xx kodlamasıyla yazılmış; tarayıcıları atlatmak için kullanılan bir gizleme yöntemi.',
        evidence: ev(obf.first),
      ),
    );
  }
  final uri = t['URI'];
  if (uri != null) {
    out.add(
      Finding(
        id: 'pdf.uri',
        severity: Severity.low,
        titleTr: 'PDF içinde web bağlantısı eylemi',
        reasonTr: 'Belge bir web adresine yönlendirebilir (/URI). Çoğu zaman zararsızdır; adresi tıklamadan önce kontrol edin.',
        evidence: ev(uri),
      ),
    );
  }
  final obj = t['ObjStm'];
  if (obj != null) {
    out.add(
      Finding(
        id: 'pdf.objstm',
        severity: Severity.info,
        titleTr: 'Nesneler sıkıştırılmış akışlarda',
        reasonTr: 'Bazı nesneler sıkıştırılmış olduğu için yukarıdaki sayımlar alt sınırdır; gizli öğeler görünmeyebilir.',
        evidence: ev(obj),
      ),
    );
  }
  final enc = t['Encrypt'];
  if (enc != null) {
    out.add(
      Finding(
        id: 'pdf.encrypted',
        severity: Severity.info,
        titleTr: 'PDF şifreli',
        reasonTr: 'İçerik şifreli olduğundan taranamadı.',
        evidence: ev(enc),
      ),
    );
  }
  return out;
}
