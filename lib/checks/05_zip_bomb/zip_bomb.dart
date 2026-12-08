// CHECK 5: ZIP bomb sign
// Looks at:      the sizes written in the package list (nothing is unpacked)
// Function:      checkZipBomb()
// Compares with: the two size limits at the bottom of this file
// Caught when:   the unpacked size is over 100 times the file size, or over 1 GB
library;

import '../../engine/verdict.dart';
import '../check.dart';

const Check zipBombCheck = Check(
  number: 5,
  titleTr: 'ZIP bombası belirtisi',
  group: CheckGroup.packageType,
  run: checkZipBomb,
);

CheckResult checkZipBomb(ScanContext ctx) {
  final zip = ctx.zip;
  if (zip == null) {
    return notNeeded(
      zipBombCheck,
      'ZIP bombası yalnızca sıkıştırılmış paketlerde olur. Bu dosya paket değil.',
    );
  }

  // How many times bigger the package becomes when unpacked.
  final ratio = zip.ratio;
  final findings = <Finding>[];
  if (ratio > maxRatio || zip.totalUncompressed > maxUnpackedBytes) {
    final mb = (zip.totalUncompressed / (1 << 20)).toStringAsFixed(0);
    findings.add(
      Finding(
        id: 'zip.bomb',
        severity: Severity.high,
        titleTr: 'Zip bombası belirtisi',
        reasonTr:
            'Dosya diskte küçük ama açılınca yaklaşık $mb MB olacak (oran ${ratio.toStringAsFixed(0)}:1). Açılırsa cihazın belleğini ve diskini doldurabilir.',
        evidence: Evidence(
          offset: 0,
          bytesHex: 'ratio=${ratio.toStringAsFixed(1)}',
        ),
      ),
    );
  }

  return fromFindings(
    zipBombCheck,
    findings,
    passedWhyTr: 'Paketin açılmış boyutu, sıkışmış boyutuna göre makul; şişirilmiş bir paket değil.',
    foundTr:
        'Paket küçük görünüyor ama açılınca çok büyük bir boyuta ulaşacak.',
    adviceTr: 'açma, kimden geldiğini doğrulayamıyorsan sil.',
  );
}

// ---- Rules this check compares against ----

/// More than this many times bigger when unpacked is suspicious.
const maxRatio = 100;

/// More than 1 GB when unpacked is suspicious, whatever the ratio.
const maxUnpackedBytes = 1 << 30;
