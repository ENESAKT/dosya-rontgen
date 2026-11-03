import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../screens/home.dart';
import '../screens/intro.dart';
import '../screens/misc.dart';
import '../screens/result.dart';
import '../screens/scan.dart';
import 'ui.dart';
import 'strings.dart';

CustomTransitionPage<void> _fade(GoRouterState s, Widget child) =>
    CustomTransitionPage<void>(
      key: s.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
    );

GoRouter buildRouter(WidgetRef ref) => GoRouter(
  initialLocation: '/splash',
  // Android hands the opened file's content:// URI to the engine as the first route.
  redirect: (_, state) =>
      state.uri.hasScheme || state.uri.host.isNotEmpty ? '/splash' : null,
  routes: [
    GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
    GoRoute(path: '/onb', builder: (_, _) => const OnboardingScreen()),
    GoRoute(path: '/izin', builder: (_, _) => const PermissionScreen()),
    ShellRoute(
      builder: (context, state, child) =>
          TabShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(
          path: '/home',
          pageBuilder: (_, s) => _fade(s, const HomeScreen()),
        ),
        GoRoute(
          path: '/gecmis',
          pageBuilder: (_, s) => _fade(s, const HistoryScreen()),
        ),
        GoRoute(
          path: '/ogren',
          pageBuilder: (_, s) => _fade(s, const HowScreen()),
        ),
        GoRoute(
          path: '/ayarlar',
          pageBuilder: (_, s) => _fade(s, const SettingsScreen()),
        ),
      ],
    ),
    GoRoute(path: '/paylas', builder: (_, _) => const ShareLandingScreen()),
    GoRoute(path: '/ornekler', builder: (_, _) => const SamplesScreen()),
    GoRoute(path: '/tarama', builder: (_, _) => const ScanningScreen()),
    GoRoute(path: '/sonuc', builder: (_, _) => const ResultScreen()),
    GoRoute(path: '/bulgular', builder: (_, _) => const FindingsScreen()),
    GoRoute(path: '/arsiv', builder: (_, _) => const ArchiveScreen()),
    GoRoute(path: '/parmak-izi', builder: (_, _) => const FingerprintScreen()),
    GoRoute(path: '/vt-key', builder: (_, _) => const VtKeyScreen()),
    GoRoute(path: '/vt-cevrimdisi', builder: (_, _) => const VtOfflineScreen()),
    GoRoute(
      path: '/hata/:kind',
      builder: (_, s) => ErrorScreen(kind: s.pathParameters['kind']!),
    ),
    GoRoute(path: '/gizlilik', builder: (_, _) => const PrivacyScreen()),
    GoRoute(path: '/hakkinda', builder: (_, _) => const AboutScreen()),
    GoRoute(path: '/veri-sil', builder: (_, _) => const DeleteDataScreen()),
  ],
  errorBuilder: (_, _) => const Scaffold(body: Center(child: Text(S.appName))),
);

// Tab icons.
const tabIcons = [
  Icons.crop_free_rounded,
  Icons.history_rounded,
  Icons.menu_book_outlined,
  Icons.settings_outlined,
];
const tabPaths = ['/home', '/gecmis', '/ogren', '/ayarlar'];

class TabShell extends StatelessWidget {
  const TabShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final idx = tabPaths.indexOf(location).clamp(0, 3);
    return Scaffold(
      backgroundColor: C.paper,
      body: SafeArea(bottom: false, child: child),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: C.line)),
        ),
        padding: EdgeInsets.only(
          top: 8,
          bottom: MediaQuery.of(context).padding.bottom > 0
              ? MediaQuery.of(context).padding.bottom - 6
              : 8,
        ),
        child: Row(
          children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: InkWell(
                  onTap: () => context.go(tabPaths[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          tabIcons[i],
                          size: 26,
                          color: i == idx ? (i == 0 ? C.red : C.ink) : C.dim,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          S.tabs[i],
                          style: txt(
                            11,
                            weight: FontWeight.w600,
                            color: i == idx ? C.ink : C.dim,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
