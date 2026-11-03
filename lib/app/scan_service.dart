// Runs the engine in a background isolate and streams real progress.
// The file is only read (random access); it is never extracted, executed or uploaded.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engine/analyzer.dart';
import '../engine/hashes.dart';
import '../engine/signatures.dart';
import '../engine/source.dart';
import '../engine/verdict.dart';
import '../engine/zip_listing.dart';
import 'history.dart';
import 'models.dart';

const deepScanLimit = 256 * 1024 * 1024;

enum ScanError { unreadable, tooBig, encrypted, unknown }

class ScanState {
  const ScanState({
    this.name = '',
    this.size = 0,
    this.origin = '',
    this.step = 0,
    this.stepLabels = const [],
    this.headHex,
    this.result,
    this.error,
    this.running = false,
  });
  final String name, origin;
  final int size;
  final int step; // completed steps, 0..5
  final List<String> stepLabels;
  final String? headHex;
  final ScanResult? result;
  final ScanError? error;
  final bool running;

  double get progress => step / 5;
  bool get finished => !running && (result != null || error != null);

  ScanState copy({
    int? step,
    List<String>? stepLabels,
    String? headHex,
    ScanResult? result,
    ScanError? error,
    bool? running,
  }) => ScanState(
    name: name,
    size: size,
    origin: origin,
    step: step ?? this.step,
    stepLabels: stepLabels ?? this.stepLabels,
    headHex: headHex ?? this.headHex,
    result: result ?? this.result,
    error: error ?? this.error,
    running: running ?? this.running,
  );
}

class ScanController extends Notifier<ScanState> {
  Isolate? _isolate;
  ReceivePort? _port;

  @override
  ScanState build() => const ScanState();

  Future<void> start({
    required String path,
    required String displayName,
    required String origin,
  }) async {
    cancel();
    int size = 0;
    try {
      size = File(path).lengthSync();
    } catch (_) {
      state = ScanState(
        name: displayName,
        origin: origin,
        error: ScanError.unreadable,
      );
      return;
    }
    state = ScanState(
      name: displayName,
      size: size,
      origin: origin,
      running: true,
      stepLabels: const [],
    );
    final port = ReceivePort();
    _port = port;
    _isolate = await Isolate.spawn(_worker, [
      port.sendPort,
      path,
      displayName,
      size,
    ]);
    port.listen((msg) {
      final m = (msg as Map).cast<String, dynamic>();
      switch (m['t']) {
        case 'step':
          state = state.copy(
            step: m['n'] as int,
            stepLabels: [...state.stepLabels, m['label'] as String],
            headHex: (m['head'] as String?) ?? state.headHex,
          );
        case 'done':
          final r = ScanResult.fromJson(
            (m['result'] as Map).cast<String, dynamic>(),
          );
          _finish(r);
        case 'error':
          state = state.copy(
            running: false,
            error: m['kind'] == 'big' ? ScanError.tooBig : ScanError.unreadable,
          );
          _close();
      }
    });
  }

  void _finish(ScanResult r) {
    final ScanError? err;
    if (r.hasFinding('zip.encrypted') && r.allEncrypted) {
      err = ScanError.encrypted;
    } else if (r.realTypeId == 'unknown' || r.realTypeId == 'empty') {
      err = ScanError.unknown;
    } else {
      err = null;
    }
    state = state.copy(running: false, step: 5, result: r, error: err);
    ref.read(historyProvider.notifier).add(r);
    _close();
  }

  void cancel() {
    _close();
    if (state.running) state = const ScanState();
  }

  void _close() {
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _port?.close();
    _port = null;
  }
}

final scanProvider = NotifierProvider<ScanController, ScanState>(
  ScanController.new,
);

/// The result currently shown on result/finding screens (a fresh scan or one reopened from history).
class CurrentResult extends Notifier<ScanResult?> {
  @override
  ScanResult? build() => null;
  void set(ScanResult? r) => state = r;
}

final currentResultProvider = NotifierProvider<CurrentResult, ScanResult?>(
  CurrentResult.new,
);

// ---- isolate side ----------------------------------------------------------------------------

Future<void> _pace() => Future<void>.delayed(const Duration(milliseconds: 450));

Future<void> _worker(List<Object> args) async {
  final send = args[0] as SendPort;
  final path = args[1] as String;
  final name = args[2] as String;
  final size = args[3] as int;
  FileSource? src;
  try {
    if (size > deepScanLimit) {
      send.send({'t': 'error', 'kind': 'big'});
      return;
    }
    src = RandomAccessFileSource(path);
    final head = src.read(0, 16);
    send.send({
      't': 'step',
      'n': 1,
      'label': 'Başlık baytları okundu',
      'head': hexOf(head, 16),
    });
    await _pace();

    final match = detectType(src);
    send.send({
      't': 'step',
      'n': 2,
      'label': 'Gerçek tür belirlendi: ${match.labelTr}',
    });
    await _pace();

    ZipListing? zl;
    if (match.id == 'zip') zl = parseZip(src);
    send.send({
      't': 'step',
      'n': 3,
      'label': zl != null
          ? 'Paket içeriği listelendi (${zl.entries.length} giriş)'
          : 'İçerik yapısı incelendi',
    });
    await _pace();

    final report = analyze(src, displayName: name, withHashes: false);
    send.send({
      't': 'step',
      'n': 4,
      'label': 'Kurallar çalıştırıldı (${report.findings.length} bulgu)',
    });
    await _pace();

    final Hashes h = computeHashes(src);
    send.send({'t': 'step', 'n': 5, 'label': 'Parmak izi hesaplandı'});
    await _pace();

    final entries = <ScanEntry>[];
    var allEnc = false;
    if (zl != null) {
      final byPath = <String, String>{};
      for (final f in report.findings) {
        final p = f.evidence.entryPath;
        if (p != null) byPath.putIfAbsent(p, () => f.titleTr);
      }
      for (final e in zl.entries) {
        entries.add(
          ScanEntry(
            name: e.name,
            compressed: e.compressedSize,
            uncompressed: e.uncompressedSize,
            encrypted: e.encrypted,
            flagReason: byPath[e.name] ?? (e.encrypted ? 'şifreli' : null),
          ),
        );
      }
      final files = zl.entries.where((e) => !e.isDirectory).toList();
      allEnc = files.isNotEmpty && files.every((e) => e.encrypted);
    }
    final result = ScanResult(
      displayName: name,
      size: size,
      claimedExt: report.claimedExtension,
      realTypeId: report.realTypeId,
      realTypeLabel: report.realTypeLabelTr,
      level: report.verdict.level,
      findings: report.findings,
      md5: h.md5,
      sha1: h.sha1,
      sha256: h.sha256,
      scannedAt: DateTime.now(),
      headHex: hexOf(head, 16),
      entries: entries,
      zipRatio: zl?.ratio,
      zipTotal: zl?.totalUncompressed,
      permissions: report.apk?.permissions ?? const [],
      packageName: report.apk?.packageName,
      allEncrypted: allEnc,
    );
    send.send({'t': 'done', 'result': result.toJson()});
  } catch (_) {
    send.send({'t': 'error', 'kind': 'read'});
  } finally {
    src?.close();
  }
}
