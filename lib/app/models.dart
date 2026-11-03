import '../engine/verdict.dart';

class ScanEntry {
  const ScanEntry({
    required this.name,
    required this.compressed,
    required this.uncompressed,
    required this.encrypted,
    required this.flagReason,
  });
  final String name;
  final int compressed, uncompressed;
  final bool encrypted;
  final String? flagReason;
}

/// Serializable scan outcome. History stores everything except [headHex] and [entries].
class ScanResult {
  ScanResult({
    required this.displayName,
    required this.size,
    required this.claimedExt,
    required this.realTypeId,
    required this.realTypeLabel,
    required this.level,
    required this.findings,
    required this.md5,
    required this.sha1,
    required this.sha256,
    required this.scannedAt,
    this.headHex,
    this.entries = const [],
    this.zipRatio,
    this.zipTotal,
    this.permissions = const [],
    this.packageName,
    this.allEncrypted = false,
    this.hashed = true,
  });

  final String displayName;
  final int size;
  final String claimedExt, realTypeId, realTypeLabel;
  final VerdictLevel level;
  final List<Finding> findings;
  final String md5, sha1, sha256;
  final DateTime scannedAt;
  final String? headHex;
  final List<ScanEntry> entries;
  final double? zipRatio;
  final int? zipTotal;
  final List<String> permissions;
  final String? packageName;
  final bool allEncrypted;
  final bool hashed;

  bool hasFinding(String prefix) =>
      findings.any((f) => f.id.startsWith(prefix));
  Finding? finding(String id) => findings.where((f) => f.id == id).firstOrNull;
  bool get mismatch => findings.any((f) => f.id == 'type.mismatch');

  List<Finding> get sorted =>
      [...findings.where((f) => f.severity != Severity.info)]
        ..sort((a, b) => b.severity.index.compareTo(a.severity.index));
  int get seriousCount =>
      findings.where((f) => f.severity == Severity.high).length;

  Map<String, dynamic> toJson({bool withContent = true}) => {
    'name': displayName,
    'size': size,
    'ext': claimedExt,
    'typeId': realTypeId,
    'typeLabel': realTypeLabel,
    'level': level.name,
    'findings': [for (final f in findings) findingToJson(f)],
    'md5': md5,
    'sha1': sha1,
    'sha256': sha256,
    'at': scannedAt.millisecondsSinceEpoch,
    'hashed': hashed,
    if (withContent) ...{
      'head': headHex,
      'entries': [
        for (final e in entries)
          {
            'n': e.name,
            'c': e.compressed,
            'u': e.uncompressed,
            'e': e.encrypted,
            'f': e.flagReason,
          },
      ],
      'ratio': zipRatio,
      'ztotal': zipTotal,
      'perms': permissions,
      'pkg': packageName,
      'allEnc': allEncrypted,
    },
  };

  factory ScanResult.fromJson(Map<String, dynamic> j) => ScanResult(
    displayName: j['name'] as String,
    size: j['size'] as int,
    claimedExt: j['ext'] as String,
    realTypeId: j['typeId'] as String,
    realTypeLabel: j['typeLabel'] as String,
    level: VerdictLevel.values.byName(j['level'] as String),
    findings: [
      for (final f in (j['findings'] as List))
        findingFromJson((f as Map).cast<String, dynamic>()),
    ],
    md5: j['md5'] as String,
    sha1: j['sha1'] as String,
    sha256: j['sha256'] as String,
    scannedAt: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    hashed: (j['hashed'] as bool?) ?? true,
    headHex: j['head'] as String?,
    entries: [
      for (final e in ((j['entries'] as List?) ?? const []))
        ScanEntry(
          name: (e as Map)['n'] as String,
          compressed: e['c'] as int,
          uncompressed: e['u'] as int,
          encrypted: e['e'] as bool,
          flagReason: e['f'] as String?,
        ),
    ],
    zipRatio: (j['ratio'] as num?)?.toDouble(),
    zipTotal: j['ztotal'] as int?,
    permissions: [
      for (final p in ((j['perms'] as List?) ?? const [])) p as String,
    ],
    packageName: j['pkg'] as String?,
    allEncrypted: (j['allEnc'] as bool?) ?? false,
  );
}

Map<String, dynamic> findingToJson(Finding f) => {
  'id': f.id,
  'sev': f.severity.name,
  'title': f.titleTr,
  'reason': f.reasonTr,
  'off': f.evidence.offset,
  'hex': f.evidence.bytesHex,
  'path': f.evidence.entryPath,
};

Finding findingFromJson(Map<String, dynamic> j) => Finding(
  id: j['id'] as String,
  severity: Severity.values.byName(j['sev'] as String),
  titleTr: j['title'] as String,
  reasonTr: j['reason'] as String,
  evidence: Evidence(
    offset: j['off'] as int?,
    bytesHex: j['hex'] as String?,
    entryPath: j['path'] as String?,
  ),
);

const typeShort = {
  'pe': 'EXE',
  'ooxml': 'OFFICE',
  'ole2': 'OLE2',
  'text': 'METİN',
  'unknown': '?',
  'empty': 'BOŞ',
  'jpeg': 'JPEG',
  'macho': 'MACH-O',
  'cafebabe': 'CLASS',
  'script': 'BETİK',
};

String shortType(String id) => typeShort[id] ?? id.toUpperCase();

String fmtSize(int b) {
  if (b < 1024) return '$b bayt';
  if (b < 1024 * 1024) {
    return '${(b / 1024).toStringAsFixed(1).replaceAll('.', ',')} KB';
  }
  if (b < 1024 * 1024 * 1024) {
    return '${(b / 1048576).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }
  return '${(b / 1073741824).toStringAsFixed(1).replaceAll('.', ',')} GB';
}

const _months = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

String fmtWhen(DateTime d) =>
    '${d.day} ${_months[d.month - 1]} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String fmtTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String levelLabel(VerdictLevel l) => switch (l) {
  VerdictLevel.kirmizi => 'Kırmızı bayrak var',
  VerdictLevel.dikkat => 'Dikkat',
  VerdictLevel.bulunamadi => 'Kırmızı bayrak bulunamadı',
};
