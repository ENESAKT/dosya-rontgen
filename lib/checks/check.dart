/// Shared building blocks for the 12 checks.
///
/// Every check lives in its own numbered folder (01_double_extension ... 12_sha256_fingerprint)
/// and every check file has the same shape:
///   1. a header: what it looks at, which function does the work, what it compares with,
///   2. one function that returns a [CheckResult],
///   3. at the bottom, the list (the rule) it compares against.
///
/// Before the checks run, the file is read once and the facts are written into a [ScanContext]
/// (real type from the first bytes, the ZIP listing, the APK manifest). The checks then run strictly
/// 1 -> 12 and only read those facts. Nothing is opened, executed, extracted or uploaded.
library;

import '../engine/apk_manifest.dart';
import '../engine/source.dart';
import '../engine/verdict.dart';
import '../engine/zip_listing.dart';

/// The four results a check can have. There is deliberately no "safe".
enum CheckStatus {
  /// Nothing wrong was found ("Geçti").
  passed,

  /// A serious problem was found ("Takıldı").
  caught,

  /// Something worth a look was found ("Dikkat").
  warning,

  /// This check does not fit this kind of file ("Gerekmedi").
  notNeeded,
}

/// The four groups on the screen. The group colour is identity only, never a result.
enum CheckGroup {
  nameTricks('Ad hileleri'),
  packageType('Paket türü'),
  documentContent('Belge içeriği'),
  fingerprint('Parmak izi');

  const CheckGroup(this.labelTr);
  final String labelTr;
}

/// Everything the checks may look at, filled once before check 1 runs.
class ScanContext {
  ScanContext({
    required this.src,
    required this.displayName,
    required this.extension,
  });

  /// The file, read only in small pieces.
  final FileSource src;

  /// The name as the sender gave it. It may contain tricks (invisible characters).
  final String displayName;

  /// The last extension in lower case, with invisible characters removed ("pdf").
  final String extension;

  /// Real type from the content: pdf, zip, apk, ooxml, ole2, png, jpeg, gif, pe, html, svg, text, empty, unknown.
  String realType = 'unknown';

  /// The real type in Turkish, for the screen ("Android uygulaması (APK)").
  String realTypeLabelTr = '';

  /// Where the proof of the real type is, and the bytes found there ("50 4B 03 04" at 0).
  int typeOffset = 0;
  String typeBytesHex = '';

  /// The list of files inside, when the file is a ZIP (APK and Office files are ZIPs too).
  ZipListing? zip;

  /// The decoded AndroidManifest.xml, when the file is an APK.
  ApkManifestInfo? apk;
  String? apkManifestPath;

  /// SHA-256 fingerprint, filled by check 12.
  String? sha256;
}

/// One check: its number, its Turkish title, its group and the function that runs it.
class Check {
  const Check({
    required this.number,
    required this.titleTr,
    required this.group,
    required this.run,
  });

  final int number;
  final String titleTr;
  final CheckGroup group;
  final CheckResult Function(ScanContext ctx) run;
}

/// What one check decided, in words a non-expert understands.
class CheckResult {
  const CheckResult({
    required this.number,
    required this.titleTr,
    required this.group,
    required this.status,
    required this.shortTr,
    this.findings = const [],
    this.foundTr = '',
    this.becauseTr = '',
    this.adviceTr = '',
    this.whyTr = '',
  });

  final int number;
  final String titleTr;
  final CheckGroup group;
  final CheckStatus status;

  /// One line under the title while scanning ("Sorun bulunamadı").
  final String shortTr;

  /// The raw findings with evidence (offset + bytes, or entry path).
  final List<Finding> findings;

  /// For caught / warning: "Burada şu var", "Bu yüzden takıldı", "Ne yapmalı".
  final String foundTr;
  final String becauseTr;
  final String adviceTr;

  /// For passed / not needed: "Neden geçti" / "Neden gerekmedi" (one sentence).
  final String whyTr;
}

/// The check found nothing. [whyTr] says in one sentence why it passed.
CheckResult passed(Check c, String whyTr) => CheckResult(
  number: c.number,
  titleTr: c.titleTr,
  group: c.group,
  status: CheckStatus.passed,
  shortTr: 'Sorun bulunamadı',
  whyTr: whyTr,
);

/// The check does not fit this file. [whyTr] says where that thing normally lives
/// and why this file has none, e.g. "Makro yalnızca Word, Excel ve PowerPoint dosyalarında olur...".
CheckResult notNeeded(Check c, String whyTr) => CheckResult(
  number: c.number,
  titleTr: c.titleTr,
  group: c.group,
  status: CheckStatus.notNeeded,
  shortTr: 'Bu dosya için gerekmedi',
  whyTr: whyTr,
);

/// Turns the findings of a check into its result:
/// no findings -> passed, any high finding -> caught, otherwise -> warning.
CheckResult fromFindings(
  Check c,
  List<Finding> findings, {
  required String passedWhyTr,
  required String foundTr,
  required String adviceTr,
}) {
  if (findings.isEmpty) return passed(c, passedWhyTr);
  final high = findings.any((f) => f.severity == Severity.high);
  final onlyInfo = findings.every((f) => f.severity == Severity.info);
  if (onlyInfo) return passed(c, passedWhyTr);
  return CheckResult(
    number: c.number,
    titleTr: c.titleTr,
    group: c.group,
    status: high ? CheckStatus.caught : CheckStatus.warning,
    shortTr: worstOf(findings).titleTr,
    findings: findings,
    foundTr: foundTr,
    becauseTr: worstOf(findings).reasonTr,
    adviceTr: adviceTr,
  );
}

/// Last extension in lower case, with invisible name characters removed first:
/// "rapor\u202Efdp.exe" -> "exe", "a.b.PDF" -> "pdf". Empty when there is none.
String cleanExtension(String name) {
  final clean = name.replaceAll(invisibleNameChars, '');
  final base = clean.split(RegExp(r'[\\/]')).last;
  final i = base.lastIndexOf('.');
  return i < 0 ? '' : base.substring(i + 1).toLowerCase();
}

/// Characters that cannot be seen in a file name: direction controls and zero-width characters.
final invisibleNameChars = RegExp(
  r'[\u202A-\u202E\u2066-\u2069\u200B-\u200F\uFEFF]',
);

/// The most serious finding (high before medium before low), shown first on the screen.
Finding worstOf(List<Finding> findings) =>
    findings.reduce((a, b) => b.severity.index > a.severity.index ? b : a);
