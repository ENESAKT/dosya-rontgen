// CHECK 4: ZIP / APK / Office type
// Looks at:      the list of file names inside the package (nothing is opened)
// Function:      checkPackageType()
// Compares with: the marker file names at the bottom of this file
// Caught when:   an Android app (APK) hides under a document name
library;

import '../../engine/source.dart';
import '../../engine/verdict.dart';
import '../../engine/zip_listing.dart';
import '../check.dart';

const Check packageTypeCheck = Check(
  number: 4,
  titleTr: 'ZIP / APK / Office ayrımı',
  group: CheckGroup.packageType,
  run: checkPackageType,
);

CheckResult checkPackageType(ScanContext ctx) {
  final zip = ctx.zip;
  // Not a ZIP: nothing to tell apart.
  if (zip == null) {
    return notNeeded(
      packageTypeCheck,
      'Paket ayrımı yalnızca ZIP tabanlı dosyalar için yapılır. Bu dosya ZIP değil.',
    );
  }

  // An APK is only expected under the names "apk" or "xapk".
  final findings = <Finding>[];
  if (ctx.realType == 'apk' && !apkExtensions.contains(ctx.extension)) {
    findings.add(
      Finding(
        id: 'package.apk_disguised',
        severity: Severity.high,
        titleTr: 'Belge kılığında Android uygulaması',
        reasonTr:
            'Bu bir belge değil, telefona kurulabilen bir Android uygulama paketi. Adı ise ".${ctx.extension}" diyor.',
        evidence: Evidence(entryPath: androidManifestName),
      ),
    );
  }

  return fromFindings(
    packageTypeCheck,
    findings,
    passedWhyTr: _whatIsIt(ctx, zip),
    foundTr:
        'Paketin içinde "$androidManifestName" ve "classes.dex" var; bunlar Android uygulamasına ait dosyalar.',
    adviceTr: 'kurma, kimden geldiğini doğrulayamıyorsan sil.',
  );
}

// One sentence: what the package is, in plain words.
String _whatIsIt(ScanContext ctx, ZipListing zip) {
  if (ctx.realType == 'apk') {
    return 'Paket bir Android uygulaması (APK) ve adı da buna uygun.';
  }
  if (ctx.realType == 'ooxml') {
    return 'Paket bir ${ooxmlKindName(zip)} belgesi; içinde Android uygulaması yok.';
  }
  return 'Paket sıradan bir ZIP arşivi; içinde Android uygulaması ya da Office belgesi yok.';
}

/// Decides what the ZIP is. Also used before the checks run (see all_checks.dart).
/// APK = manifest + dex file. Office = Office layout. Anything else = plain ZIP.
({String type, String labelTr}) classifyPackage(FileSource src, ZipListing zl) {
  final hasManifest = zl.has(androidManifestName);
  final hasDex = zl.entries.any((e) => dexFilePattern.hasMatch(e.name));
  if (hasManifest && hasDex) {
    return (type: 'apk', labelTr: 'Android uygulaması (APK)');
  }
  if (_looksLikeOffice(zl)) {
    final macro = _isMacroEnabled(src, zl) ? ', makro etkin' : '';
    return (
      type: 'ooxml',
      labelTr: '${ooxmlKindName(zl)} belgesi (OOXML$macro)',
    );
  }
  return (type: 'zip', labelTr: 'ZIP tabanlı arşiv');
}

// An Office file has "[Content_Types].xml" and a "word/", "xl/" or "ppt/" folder.
bool _looksLikeOffice(ZipListing zl) =>
    zl.has(officeContentTypes) &&
    zl.entries.any((e) => officeFolders.values.any(e.name.startsWith));

// Word, Excel, PowerPoint, or just Office.
String ooxmlKindName(ZipListing zl) {
  for (final kind in officeFolders.entries) {
    if (zl.entries.any((e) => e.name.startsWith(kind.value))) return kind.key;
  }
  return 'Office';
}

// Macro-enabled files (docm, xlsm, pptm) say so inside "[Content_Types].xml".
bool _isMacroEnabled(FileSource src, ZipListing zl) {
  final types = zl.find(officeContentTypes);
  if (types == null) return false;
  return memberText(src, types).toLowerCase().contains('macroenabled');
}

// ---- Rules this check compares against ----

/// The file that every Android app has.
const androidManifestName = 'AndroidManifest.xml';

/// The program file of an Android app: classes.dex, classes2.dex, ...
final dexFilePattern = RegExp(r'^classes\d*\.dex$');

/// Names under which an Android app is normal.
const apkExtensions = {'apk', 'xapk'};

/// The file list every Office document has.
const officeContentTypes = '[Content_Types].xml';

/// The folder that tells which Office program the file belongs to.
const officeFolders = {'Word': 'word/', 'Excel': 'xl/', 'PowerPoint': 'ppt/'};
