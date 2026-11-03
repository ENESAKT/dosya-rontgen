// Local scan history: name, size, hashes, verdict and findings only. Never file content.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

const _key = 'history.v1';
const _keySeen = 'onboarding.seen';
const _keySave = 'history.save';

final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('overridden in main'),
);

class HistoryController extends Notifier<List<ScanResult>> {
  @override
  List<ScanResult> build() {
    final raw = ref.read(prefsProvider).getString(_key);
    if (raw == null) return const [];
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          ScanResult.fromJson((j as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  void add(ScanResult r) {
    if (!(ref.read(prefsProvider).getBool(_keySave) ?? true)) return;
    state = [r, ...state].take(50).toList();
    _persist();
  }

  void clear() {
    state = const [];
    _persist();
  }

  void remove(ScanResult r) {
    state = state.where((e) => e != r).toList();
    _persist();
  }

  void _persist() {
    // Content-bearing fields (head bytes, entry list) are dropped before saving.
    ref
        .read(prefsProvider)
        .setString(
          _key,
          jsonEncode([for (final r in state) r.toJson(withContent: false)]),
        );
  }
}

final historyProvider = NotifierProvider<HistoryController, List<ScanResult>>(
  HistoryController.new,
);

class Flags {
  static bool seenOnboarding(SharedPreferences p) =>
      p.getBool(_keySeen) ?? false;
  static Future<void> markSeen(SharedPreferences p) =>
      p.setBool(_keySeen, true);
  static bool saveHistory(SharedPreferences p) => p.getBool(_keySave) ?? true;
  static Future<void> setSaveHistory(SharedPreferences p, bool v) =>
      p.setBool(_keySave, v);
  static Future<void> clearAll(SharedPreferences p) => p.clear();
}
