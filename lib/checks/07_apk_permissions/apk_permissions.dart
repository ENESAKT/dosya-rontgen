// CHECK 7: APK permissions
// Looks at:      the permission list in AndroidManifest.xml (already decoded before the checks)
// Function:      checkApkPermissions()
// Compares with: the risky permission set at the bottom of this file
// Caught when:   two or more dangerous permission kinds are asked together (one alone is a warning)
library;

import '../../engine/verdict.dart';
import '../check.dart';

const Check apkPermissionsCheck = Check(
  number: 7,
  titleTr: 'APK izinleri',
  group: CheckGroup.packageType,
  run: checkApkPermissions,
);

CheckResult checkApkPermissions(ScanContext ctx) {
  if (ctx.realType != 'apk') {
    return notNeeded(
      apkPermissionsCheck,
      'İzin listesi yalnızca telefon uygulamalarında (APK) olur. Bu dosya APK değil.',
    );
  }

  final path = ctx.apkManifestPath ?? 'AndroidManifest.xml';
  final info = ctx.apk;
  final findings = <Finding>[];

  if (info == null) {
    // The manifest could not be decoded.
    findings.add(
      Finding(
        id: 'apk.manifest_unreadable',
        severity: Severity.low,
        titleTr: 'Android bildirimi okunamadı',
        reasonTr: 'AndroidManifest.xml beklenen ikili biçimde değil.',
        evidence: Evidence(entryPath: path),
      ),
    );
  } else {
    // Keep only the permissions that are on the risky list.
    final hits = info.permissions.where(riskyPermissions.contains).toList();
    final names = hits.map((p) => p.split('.').last).join(', ');

    // Count the kinds: SMS, accessibility, install other apps, draw over other apps.
    final kinds = [
      hits.any((p) => p.contains('SMS')),
      hits.contains('android.permission.BIND_ACCESSIBILITY_SERVICE'),
      hits.contains('android.permission.REQUEST_INSTALL_PACKAGES'),
      hits.contains('android.permission.SYSTEM_ALERT_WINDOW'),
    ].where((asked) => asked).length;

    if (kinds >= 2) {
      findings.add(
        Finding(
          id: 'apk.permission_combo',
          severity: Severity.high,
          titleTr: 'Tehlikeli izin birleşimi',
          reasonTr:
              'Uygulama şu izinleri birlikte istiyor: $names. Bu birleşim bankacılık truva atlarında sık görülür.',
          evidence: Evidence(entryPath: path, bytesHex: names),
        ),
      );
    } else if (hits.isNotEmpty) {
      findings.add(
        Finding(
          id: 'apk.risky_permission',
          severity: Severity.medium,
          titleTr: 'Hassas izin isteniyor',
          reasonTr: 'Uygulama şu izinleri istiyor: $names.',
          evidence: Evidence(entryPath: path, bytesHex: names),
        ),
      );
    }
  }

  return fromFindings(
    apkPermissionsCheck,
    findings,
    passedWhyTr: 'Uygulamanın istediği izinler arasında SMS, erişilebilirlik gibi riskli bir izin yok.',
    foundTr: 'Uygulama, kötüye kullanılabilen izinler istiyor.',
    adviceTr: 'kurma, kimden geldiğini doğrulayamıyorsan sil.',
  );
}

// ---- Rules this check compares against ----

/// Permissions that are often abused by banking trojans and spyware.
const riskyPermissions = {
  'android.permission.SEND_SMS',
  'android.permission.READ_SMS',
  'android.permission.RECEIVE_SMS',
  'android.permission.BIND_ACCESSIBILITY_SERVICE',
  'android.permission.REQUEST_INSTALL_PACKAGES',
  'android.permission.SYSTEM_ALERT_WINDOW',
  'android.permission.BIND_DEVICE_ADMIN',
  'android.permission.READ_CALL_LOG',
};
