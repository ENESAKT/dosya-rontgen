// CHECK 6: Zip Slip (dangerous path)
// Looks at:      every file name inside the package list
// Function:      checkZipSlip()
// Compares with: the dangerous path patterns at the bottom of this file
// Caught when:   a name climbs out of its folder ("../x"), starts at the root, or has a NUL character
library;

import '../../engine/verdict.dart';
import '../check.dart';

const Check zipSlipCheck = Check(
  number: 6,
  titleTr: 'Zip Slip (tehlikeli yol)',
  group: CheckGroup.packageType,
  run: checkZipSlip,
);

CheckResult checkZipSlip(ScanContext ctx) {
  final zip = ctx.zip;
  if (zip == null) {
    return notNeeded(
      zipSlipCheck,
      'Tehlikeli yol yalnızca paketin içindeki dosya adlarında olur. Bu dosya paket değil.',
    );
  }

  // Test every name in the package against the patterns.
  final findings = <Finding>[];
  for (final entry in zip.entries) {
    if (!_isDangerousPath(entry.name)) continue;
    findings.add(
      Finding(
        id: 'zip.slip',
        severity: Severity.high,
        titleTr: 'Zip Slip: tehlikeli yol',
        reasonTr:
            'Arşivdeki "${entry.name}" girdisi üst klasöre ya da sistemin kök yoluna çıkıyor. Zayıf bir açma aracı dosyayı istediği yere yazabilir.',
        evidence: Evidence(entryPath: entry.name, offset: entry.centralOffset),
      ),
    );
  }

  return fromFindings(
    zipSlipCheck,
    findings,
    passedWhyTr: 'Paketin içindeki dosya adlarının hiçbiri üst klasöre ya da kök yola çıkmıyor.',
    foundTr:
        'Paketin içinde klasörünün dışına yazmak isteyen dosya adları var.',
    adviceTr: 'açma, kimden geldiğini doğrulayamıyorsan sil.',
  );
}

bool _isDangerousPath(String name) =>
    name.split(pathSeparators).contains(parentFolder) ||
    name.startsWith('/') ||
    name.startsWith('\\') ||
    driveLetter.hasMatch(name) ||
    name.contains(nulCharacter);

// ---- Rules this check compares against ----

/// Slash or backslash between folder names.
final pathSeparators = RegExp(r'[\\/]');

/// ".." means "go up one folder".
const parentFolder = '..';

/// A Windows drive at the start: "C:".
final driveLetter = RegExp(r'^[A-Za-z]:');

/// A NUL character can cut a name short.
const nulCharacter = '\u0000';

// Also dangerous (tested in the function above): a name that starts with "/" or "\".
