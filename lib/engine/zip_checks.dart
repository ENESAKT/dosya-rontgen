/// ZIP checks that need only the list of entries (nothing is extracted).
library;

import 'filename_tricks.dart';
import 'verdict.dart';
import 'zip_listing.dart';

/// Check 6: ZIP bomb. A tiny file that claims a huge unpacked size.
/// Suspicious when it would grow more than 100 times, or beyond 1 GB.
List<Finding> checkZipBomb(ZipListing zl) {
  final ratio = zl.ratio;
  if (ratio <= 100 && zl.totalUncompressed <= (1 << 30)) return [];
  final mb = (zl.totalUncompressed / (1 << 20)).toStringAsFixed(0);
  return [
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
  ];
}

/// Check 7: Zip Slip. An entry name that climbs out of the target folder
/// ("../x"), starts at the root ("/x", "C:") or contains a NUL character.
List<Finding> checkZipSlip(ZipListing zl) {
  final out = <Finding>[];
  for (final e in zl.entries) {
    final n = e.name;
    final slip =
        n.split(RegExp(r'[\\/]')).contains('..') ||
        n.startsWith('/') ||
        n.startsWith('\\') ||
        RegExp(r'^[A-Za-z]:').hasMatch(n) ||
        n.contains('\u0000');
    if (!slip) continue;
    out.add(
      Finding(
        id: 'zip.slip',
        severity: Severity.high,
        titleTr: 'Zip Slip: tehlikeli yol',
        reasonTr:
            'Arşivdeki "$n" girdisi üst klasöre ya da sistemin kök yoluna çıkıyor. Zayıf bir açma aracı dosyayı istediği yere yazabilir.',
        evidence: Evidence(entryPath: n, offset: e.centralOffset),
      ),
    );
  }
  return out;
}

/// Check 2 (inside the archive): an entry such as "invoice.pdf.exe".
List<Finding> checkZipEntryDoubleExtension(ZipListing zl) {
  final out = <Finding>[];
  for (final e in zl.entries) {
    if (!isDoubleExtension(e.name)) continue;
    out.add(
      Finding(
        id: 'zip.double_ext',
        severity: Severity.high,
        titleTr: 'Arşiv içinde çift uzantılı dosya',
        reasonTr:
            '"${e.name}" belge gibi görünüp çalıştırılabilir olarak bitiyor; kullanıcıyı kandırmak için kullanılan bir numara.',
        evidence: Evidence(entryPath: e.name, offset: e.centralOffset),
      ),
    );
  }
  return out;
}
