/// Findings and the final verdict. Pure Dart, no Flutter imports.
library;

enum Severity { info, low, medium, high }

/// Three user-facing levels. There is deliberately no "safe" level:
/// [VerdictLevel.bulunamadi] means "no red flags found", never "clean".
enum VerdictLevel { kirmizi, dikkat, bulunamadi }

/// Where in the file a finding comes from. At least one field is set.
class Evidence {
  const Evidence({this.offset, this.bytesHex, this.entryPath});

  final int? offset;
  final String? bytesHex;
  final String? entryPath;

  @override
  String toString() {
    final parts = <String>[
      if (entryPath != null) 'entry=$entryPath',
      if (offset != null) 'offset=0x${offset!.toRadixString(16)}',
      if (bytesHex != null) 'bytes=$bytesHex',
    ];
    return parts.join(' ');
  }
}

class Finding {
  const Finding({
    required this.id,
    required this.severity,
    required this.titleTr,
    required this.reasonTr,
    required this.evidence,
  });

  /// Stable machine id, e.g. `zip.slip`.
  final String id;
  final Severity severity;
  final String titleTr;
  final String reasonTr;
  final Evidence evidence;

  @override
  String toString() => '[$id ${severity.name}] $titleTr ($evidence)';
}

class Verdict {
  Verdict(this.findings) : level = _levelFor(findings);

  final List<Finding> findings;
  final VerdictLevel level;

  static VerdictLevel _levelFor(List<Finding> findings) {
    var worst = Severity.info;
    for (final f in findings) {
      if (f.severity.index > worst.index) worst = f.severity;
    }
    if (worst == Severity.high) return VerdictLevel.kirmizi;
    if (worst == Severity.medium || worst == Severity.low) {
      return VerdictLevel.dikkat;
    }
    return VerdictLevel.bulunamadi;
  }

  String get labelTr => switch (level) {
        VerdictLevel.kirmizi => 'Kırmızı bayrak',
        VerdictLevel.dikkat => 'Dikkat',
        VerdictLevel.bulunamadi => 'Kırmızı bayrak bulunamadı',
      };
}

String hexOf(List<int> bytes, [int max = 16]) {
  final n = bytes.length < max ? bytes.length : max;
  final sb = StringBuffer();
  for (var i = 0; i < n; i++) {
    if (i > 0) sb.write(' ');
    sb.write(bytes[i].toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString().toUpperCase();
}
