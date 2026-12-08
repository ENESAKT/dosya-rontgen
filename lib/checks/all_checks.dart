/// The 12 checks, in the order they run on the screen (1 -> 12).
///
/// Step 1, prepare: read the file once and note the facts in a [ScanContext]
///         (real type from the first bytes, the list of files inside a ZIP, the APK manifest).
/// Step 2, check: run the 12 checks strictly in order; each one only reads those facts.
library;

import '../engine/apk_manifest.dart' show parseAxml;
import '../engine/source.dart';
import '../engine/verdict.dart';
import '../engine/zip_listing.dart';
import 'check.dart';
import '01_double_extension/double_extension.dart';
import '02_hidden_characters/hidden_characters.dart';
import '03_real_file_type/real_file_type.dart';
import '04_package_type/package_type.dart';
import '05_zip_bomb/zip_bomb.dart';
import '06_zip_slip/zip_slip.dart';
import '07_apk_permissions/apk_permissions.dart';
import '08_office_macros/office_macros.dart';
import '09_office_external_links/office_external_links.dart';
import '10_pdf_actions/pdf_actions.dart';
import '11_html_svg_content/html_svg_content.dart';
import '12_sha256_fingerprint/sha256_fingerprint.dart';

/// The order on the screen. Changing this list changes the app.
const List<Check> allChecks = [
  doubleExtensionCheck, //       1  name
  hiddenCharactersCheck, //      2  name
  realFileTypeCheck, //          3  first bytes
  packageTypeCheck, //           4  inside the package
  zipBombCheck, //               5  inside the package
  zipSlipCheck, //               6  inside the package
  apkPermissionsCheck, //        7  inside the package
  officeMacrosCheck, //          8  document content
  officeExternalLinksCheck, //   9  document content
  pdfActionsCheck, //           10  document content
  htmlSvgContentCheck, //       11  document content
  sha256FingerprintCheck, //    12  fingerprint
];

/// The whole answer for one file.
class ScanReport {
  ScanReport({
    required this.displayName,
    required this.size,
    required this.realTypeLabelTr,
    required this.sha256,
    required this.results,
  }) : verdict = Verdict([for (final r in results) ...r.findings]);

  final String displayName;
  final int size;
  final String realTypeLabelTr;
  final String? sha256;

  /// Exactly 12 results, in order.
  final List<CheckResult> results;

  /// Worst level of all findings (never "safe").
  final Verdict verdict;
}

/// Step 1: read the file once and note what it really is.
ScanContext prepare(FileSource src, String displayName) {
  final ctx = ScanContext(
    src: src,
    displayName: displayName,
    extension: cleanExtension(displayName),
  );
  final match = detectRealType(src); // check 3's table
  ctx.realType = match.id;
  ctx.realTypeLabelTr = match.labelTr;
  ctx.typeOffset = match.offset;
  ctx.typeBytesHex = match.bytesHex;
  if (match.id == 'zip') {
    final zl = parseZip(src);
    ctx.zip = zl;
    if (zl != null) {
      final package = classifyPackage(src, zl); // check 4's rule
      ctx.realType = package.type;
      ctx.realTypeLabelTr = package.labelTr;
      if (package.type == 'apk') {
        final manifest = zl.find('AndroidManifest.xml')!;
        ctx.apkManifestPath = manifest.name;
        ctx.apk = parseAxml(
          readMemberHead(src, manifest, cap: 2 * 1024 * 1024),
        );
      }
    }
  }
  return ctx;
}

/// Step 2: run the 12 checks in order.
ScanReport runAllChecks(FileSource src, {required String displayName}) {
  final ctx = prepare(src, displayName);
  final results = [for (final check in allChecks) check.run(ctx)];
  return ScanReport(
    displayName: displayName,
    size: src.length,
    realTypeLabelTr: ctx.realTypeLabelTr,
    sha256: ctx.sha256,
    results: results,
  );
}
