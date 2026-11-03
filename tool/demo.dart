// Runs the DosyaRöntgen engine over demo samples and prints a table.
//
//   dart run tool/demo.dart                 # every file in samples/out
//   dart run tool/demo.dart <file-or-dir>…  # your own files (e.g. a built APK)
//   dart run tool/demo.dart -v              # also print every finding with evidence
//
// The engine only reads bytes; nothing is opened, executed, extracted or uploaded.
import 'dart:convert';
import 'dart:io';

import 'package:dosya_rontgen/engine/analyzer.dart';
import 'package:dosya_rontgen/engine/source.dart';
import 'package:dosya_rontgen/engine/verdict.dart';

String _pad(String s, int n) =>
    s.length >= n ? '${s.substring(0, n - 1)}…' : s.padRight(n);

void main(List<String> args) {
  final verbose = args.contains('-v');
  final targets = args.where((a) => a != '-v').toList();
  if (targets.isEmpty) targets.add('samples/out');

  final files = <File>[];
  for (final t in targets) {
    if (FileSystemEntity.isDirectorySync(t)) {
      files.addAll(
        Directory(t).listSync().whereType<File>().where(
          (f) =>
              !f.uri.pathSegments.last.startsWith('_') &&
              !f.uri.pathSegments.last.startsWith('.'),
        ),
      );
    } else {
      files.add(File(t));
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));

  // Optional per-sample display names (RTLO / padded names cannot be real file names) and expectations.
  final manifest = <String, Map<String, dynamic>>{};
  for (final t in targets) {
    final m = File('$t/_manifest.json');
    if (FileSystemEntity.isDirectorySync(t) && m.existsSync()) {
      final json = jsonDecode(m.readAsStringSync()) as Map<String, dynamic>;
      json.forEach((k, v) => manifest[k] = (v as Map).cast<String, dynamic>());
    }
  }

  stdout.writeln(
    '${_pad('file', 22)} ${_pad('real type', 34)} ${_pad('verdict', 11)} ${_pad('expect', 17)} findings',
  );
  stdout.writeln('-' * 120);
  var mismatches = 0;
  for (final f in files) {
    final base = f.uri.pathSegments.last;
    final info = manifest[base];
    final display = (info?['displayName'] as String?) ?? base;
    final src = RandomAccessFileSource(f.path);
    try {
      final r = analyze(src, displayName: display);
      final level = r.verdict.level.name;
      final expect = info?['expect'] as String?;
      final ok = expect == null ? '-' : (expect == level ? 'OK' : 'MISMATCH');
      if (ok == 'MISMATCH') mismatches++;
      final ids = r.findings
          .where((x) => x.severity != Severity.info)
          .map((x) => x.id)
          .toSet()
          .join(', ');
      stdout.writeln(
        '${_pad(base, 22)} ${_pad(r.realTypeLabelTr, 34)} ${_pad(level, 11)} ${_pad(expect == null ? '' : '$expect $ok', 17)} $ids',
      );
      if (verbose) {
        stdout.writeln('    sha256 ${r.hashes?.sha256}');
        if (r.apk != null) {
          stdout.writeln(
            '    apk package=${r.apk!.packageName} permissions=${r.apk!.permissions.length}',
          );
        }
        for (final x in r.findings) {
          stdout.writeln(
            '    ${x.severity.name.padRight(6)} ${x.id}: ${x.titleTr} (${x.evidence})',
          );
        }
      }
    } finally {
      src.close();
    }
  }
  stdout.writeln('-' * 120);
  stdout.writeln(
    mismatches == 0
        ? 'All expectations met.'
        : '$mismatches sample(s) did not get the expected verdict.',
  );
  exit(mismatches == 0 ? 0 : 1);
}
