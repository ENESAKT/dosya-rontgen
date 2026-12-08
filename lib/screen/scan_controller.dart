// The one state machine of the app: idle -> scanning -> done (or error) -> idle.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../checks/all_checks.dart';
import '../engine/source.dart';

enum Phase { idle, scanning, done, error }

/// Files bigger than this are refused (the engine reads in pieces, but the demo stays small).
const maxBytes = 256 * 1024 * 1024;

class ScanState {
  const ScanState({
    this.phase = Phase.idle,
    this.step = 0,
    this.name = '',
    this.report,
    this.error,
  });

  final Phase phase;

  /// How many checks are already revealed (0..12).
  final int step;
  final String name;
  final ScanReport? report;
  final String? error;
}

class ScanController extends Notifier<ScanState> {
  // Every start/reset gets a new number; an old run that wakes up later sees it is outdated.
  int _run = 0;

  @override
  ScanState build() => const ScanState();

  Future<void> start(String path, String name) async {
    final me = ++_run;
    state = ScanState(phase: Phase.scanning, name: name);
    try {
      if (File(path).lengthSync() > maxBytes) {
        state = ScanState(
          phase: Phase.error,
          name: name,
          error: 'Bu dosya çok büyük (256 MB üstü). Daha küçük bir dosya seç.',
        );
        return;
      }
      // The engine runs once, in the background.
      final report = await Isolate.run(() {
        final src = RandomAccessFileSource(path);
        try {
          return runAllChecks(src, displayName: name);
        } finally {
          src.close();
        }
      });
      if (me != _run) return;
      // Reveal the rows strictly 1 -> 12, 700 ms each.
      for (var n = 1; n <= report.results.length; n++) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (me != _run) return;
        state = ScanState(
          phase: Phase.scanning,
          step: n,
          name: name,
          report: report,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (me != _run) return;
      state = ScanState(
        phase: Phase.done,
        step: 12,
        name: name,
        report: report,
      );
    } catch (_) {
      if (me != _run) return;
      state = ScanState(
        phase: Phase.error,
        name: name,
        error: 'Bu dosya okunamadı. Başka bir dosya seç.',
      );
    }
  }

  void reset() {
    _run++;
    state = const ScanState();
  }
}

final scanProvider = NotifierProvider<ScanController, ScanState>(
  ScanController.new,
);
