/// Streaming MD5 / SHA-1 / SHA-256 in a single pass.
library;

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';

import 'source.dart';

class Hashes {
  const Hashes({required this.md5, required this.sha1, required this.sha256});
  final String md5;
  final String sha1;
  final String sha256;

  /// Hash-only lookup page. The file itself is never uploaded.
  String get virusTotalUrl => 'https://www.virustotal.com/gui/file/$sha256';
}

Hashes computeHashes(FileSource src, {int chunk = 1 << 20}) {
  final m = AccumulatorSink<Digest>();
  final s1 = AccumulatorSink<Digest>();
  final s256 = AccumulatorSink<Digest>();
  final cm = md5.startChunkedConversion(m);
  final c1 = sha1.startChunkedConversion(s1);
  final c256 = sha256.startChunkedConversion(s256);
  var pos = 0;
  while (pos < src.length) {
    final data = src.read(pos, chunk);
    if (data.isEmpty) break;
    cm.add(data);
    c1.add(data);
    c256.add(data);
    pos += data.length;
  }
  cm.close();
  c1.close();
  c256.close();
  return Hashes(
    md5: m.events.single.toString(),
    sha1: s1.events.single.toString(),
    sha256: s256.events.single.toString(),
  );
}
