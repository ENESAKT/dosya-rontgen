// CHECK 12: SHA-256 fingerprint
// Looks at:      the whole file, read in 1 MB pieces
// Function:      checkSha256Fingerprint()
// Compares with: nothing. The fingerprint is the file's ID: the same file always gives the
//                same 64 characters, and one changed byte gives a completely different one.
// Caught when:   never. This check only writes the fingerprint (it always passes).
library;

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';

import '../check.dart';

const Check sha256FingerprintCheck = Check(
  number: 12,
  titleTr: 'SHA-256 parmak izi',
  group: CheckGroup.fingerprint,
  run: checkSha256Fingerprint,
);

CheckResult checkSha256Fingerprint(ScanContext ctx) {
  // Feed the file to SHA-256 piece by piece, so a big file never sits in memory whole.
  final sink = AccumulatorSink<Digest>();
  final hasher = sha256.startChunkedConversion(sink);
  var pos = 0;
  while (pos < ctx.src.length) {
    final piece = ctx.src.read(pos, sha256ChunkSize);
    if (piece.isEmpty) break;
    hasher.add(piece);
    pos += piece.length;
  }
  hasher.close();

  // 64 lowercase hex characters
  final fingerprint = sink.events.single.toString();
  ctx.sha256 = fingerprint;

  final result = passed(
    sha256FingerprintCheck,
    'Dosyadan 64 karakterlik parmak izi çıkarıldı. Hiçbir yere gönderilmedi.',
  );
  return CheckResult(
    number: result.number,
    titleTr: result.titleTr,
    group: result.group,
    status: result.status,
    shortTr: '${fingerprint.substring(0, 4)}...${fingerprint.substring(60)}',
    whyTr: result.whyTr,
  );
}

// ---- Rules this check compares against ----

/// Read the file in pieces of 1 MB.
const int sha256ChunkSize = 1 << 20;
