import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/actions.dart';
import 'app/history.dart';
import 'app/router.dart';
import 'app/strings.dart';
import 'app/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent),
  );
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs)],
      child: const DosyaRontgenApp(),
    ),
  );
}

class DosyaRontgenApp extends ConsumerStatefulWidget {
  const DosyaRontgenApp({super.key});
  @override
  ConsumerState<DosyaRontgenApp> createState() => _AppState();
}

class _AppState extends ConsumerState<DosyaRontgenApp> {
  StreamSubscription<List<SharedMediaFile>>? _sub;
  late final GoRouter _router = buildRouter(ref);

  @override
  void initState() {
    super.initState();
    // Android share / open-with intent. iOS needs a Share Extension (not part of the demo build).
    if (Platform.isAndroid) {
      ReceiveSharingIntent.instance.getInitialMedia().then(_onShared);
      _sub = ReceiveSharingIntent.instance.getMediaStream().listen(_onShared);
    }
  }

  void _onShared(List<SharedMediaFile> files) {
    if (files.isEmpty) return;
    final f = files.first;
    final ctx = _router.routerDelegate.navigatorKey.currentContext;
    if (ctx == null) return;
    final name = f.path.split('/').last;
    ref.read(currentSharedProvider.notifier).set((f.path, name));
    ReceiveSharingIntent.instance.reset();
    // Wait one frame so a cold start finishes splash routing first.
    Future<void>.delayed(const Duration(milliseconds: 2200), () {
      final c = _router.routerDelegate.navigatorKey.currentContext;
      if (c != null && c.mounted) {
        beginScanFromShare(c, ref, f.path, name);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(),
      routerConfig: _router,
    );
  }
}
