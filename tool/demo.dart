// Runs the 12 checks over the demo samples and prints one line per file.
//
//   dart run tool/demo.dart                 # every file in assets/demo-samples
//   dart run tool/demo.dart <file-or-dir>…  # your own files
//   dart run tool/demo.dart -v              # also print every check with its reason
//
// Column "1..12": one letter per check, in order.
//   P = passed (Geçti)   X = caught (Takıldı)   ! = warning (Dikkat)   - = not needed (Gerekmedi)
// The checks only read bytes; nothing is opened, executed, extracted or uploaded.
import 'dart:convert';
import 'dart:io';

import 'package:dosya_rontgen/checks/all_checks.dart';
import 'package:dosya_rontgen/checks/check.dart';
import 'package:dosya_rontgen/engine/source.dart';

String _pad(String s, int n) =>
    s.length >= n ? '${s.substring(0, n - 1)}…' : s.padRight(n);

const _letter = {
  CheckStatus.passed: 'P',
  CheckStatus.caught: 'X',
  CheckStatus.warning: '!',
  CheckStatus.notNeeded: '-',
};

void main(List<String> args) {
  final verbose = args.contains('-v');
  final targets = args.where((a) => a != '-v').toList();
  if (targets.isEmpty) targets.add('assets/demo-samples');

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

  // Optional display names (tricky names cannot be real file names) and expected verdicts.
  final manifest = <String, Map<String, dynamic>>{};
  for (final t in targets) {
    final m = File('$t/_manifest.json');
    if (FileSystemEntity.isDirectorySync(t) && m.existsSync()) {
      final json = jsonDecode(m.readAsStringSync()) as Map<String, dynamic>;
      json.forEach((k, v) => manifest[k] = (v as Map).cast<String, dynamic>());
    }
  }

  stdout.writeln(
    '${_pad('file', 22)} ${_pad('real type', 34)} 1..12         ${_pad('verdict', 11)} expect',
  );
  stdout.writeln('-' * 100);
  var mismatches = 0;
  for (final f in files) {
    final base = f.uri.pathSegments.last;
    final info = manifest[base];
    final display = (info?['displayName'] as String?) ?? base;
    final src = RandomAccessFileSource(f.path);
    try {
      final r = runAllChecks(src, displayName: display);
      final row = r.results.map((c) => _letter[c.status]).join();
      final level = r.verdict.level.name;
      final expect = info?['expect'] as String?;
      final ok = expect == null ? '' : (expect == level ? 'OK' : 'MISMATCH');
      if (ok == 'MISMATCH') mismatches++;
      stdout.writeln(
        '${_pad(base, 22)} ${_pad(r.realTypeLabelTr, 34)} $row  ${_pad(level, 11)} ${expect ?? ''} $ok',
      );
      if (verbose) {
        stdout.writeln('    sha256 ${r.sha256}');
        for (final c in r.results) {
          final text =
              c.status == CheckStatus.caught || c.status == CheckStatus.warning
              ? '${c.foundTr} | ${c.becauseTr} | ${c.adviceTr}'
              : c.whyTr;
          stdout.writeln(
            '    ${c.number.toString().padLeft(2)} ${_letter[c.status]} ${c.titleTr}: $text',
          );
        }
      }
    } finally {
      src.close();
    }
  }
  stdout.writeln('-' * 100);
  stdout.writeln(
    mismatches == 0
        ? 'All expectations met.'
        : '$mismatches sample(s) did not get the expected verdict.',
  );
  exit(mismatches == 0 ? 0 : 1);
}
