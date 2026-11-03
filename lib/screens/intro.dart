import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/history.dart';
import '../app/strings.dart';
import '../app/ui.dart';

class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 56});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: C.film,
      borderRadius: BorderRadius.circular(size * 0.285),
    ),
    child: CustomPaint(painter: _LogoPainter()),
  );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final doc = Paint()
      ..color = C.bone
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeJoin = StrokeJoin.round;
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.30, w * 0.22, w * 0.40, w * 0.56),
      Radius.circular(w * 0.05),
    );
    canvas.drawRRect(r, doc);
    canvas.drawLine(
      Offset(w * 0.20, w * 0.52),
      Offset(w * 0.80, w * 0.52),
      Paint()
        ..color = C.scan
        ..strokeWidth = w * 0.05
        ..strokeCap = StrokeCap.round,
    );
    final t = Paint()
      ..color = C.bone
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.38, w * 0.33), Offset(w * 0.56, w * 0.33), t);
    canvas.drawLine(Offset(w * 0.38, w * 0.62), Offset(w * 0.60, w * 0.62), t);
    canvas.drawLine(Offset(w * 0.38, w * 0.70), Offset(w * 0.52, w * 0.70), t);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashState();
}

class _SplashState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1800), _go);
  }

  void _go() {
    if (!mounted) return;
    final seen = Flags.seenOnboarding(ref.read(prefsProvider));
    context.go(seen ? '/home' : '/onb');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.film,
    body: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _go,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: C.film2,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: C.filmLine),
              ),
              child: CustomPaint(painter: _LogoPainter()),
            ),
            const Gap(22),
            Text(
              S.appName,
              style: txt(
                30,
                color: Colors.white,
                weight: FontWeight.w800,
                spacing: -0.4,
              ),
            ),
            const Gap(6),
            Text(S.tagline, style: txt(16, color: C.boneDim)),
          ],
        ),
      ),
    ),
  );
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnbState();
}

class _OnbState extends State<OnboardingScreen> {
  final _c = PageController();
  int _i = 0;

  void _next() {
    if (_i == 2) {
      context.go('/izin');
    } else {
      _c.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      (const _Onb1(), S.onb1Title, S.onb1Body),
      (const _Onb2(), S.onb2Title, S.onb2Body),
      (const _Onb3(), S.onb3Title, S.onb3Body),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 52,
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => context.go('/izin'),
                  child: Text(
                    S.skip,
                    style: txt(16, color: C.dim, weight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _c,
                onPageChanged: (v) => setState(() => _i = v),
                children: [
                  for (final p in pages)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Gap(8),
                          p.$1,
                          const Gap(28),
                          Text(
                            p.$2,
                            style: txt(
                              28,
                              weight: FontWeight.w800,
                              height: 1.15,
                              spacing: -0.4,
                            ),
                          ),
                          const Gap(12),
                          Text(
                            p.$3,
                            style: txt(17, color: C.dim, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _i ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _i ? C.ink : C.line,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              child: Btn(_i == 2 ? S.start : S.next, onTap: _next),
            ),
          ],
        ),
      ),
    );
  }
}

class _Onb1 extends StatelessWidget {
  const _Onb1();
  @override
  Widget build(BuildContext context) => FilmPanel(
    padding: const EdgeInsets.all(18),
    radius: 20,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Lab('Ad diyor ki', dark: true),
        const Gap(8),
        Text(
          'PDF',
          style: txt(40, color: Colors.white, weight: FontWeight.w800),
        ),
        Text('kargo-bilgisi.pdf', style: txt(15, color: C.bone)),
        const Gap(16),
        Center(
          child: Text(
            '≠',
            style: txt(34, color: C.scan, weight: FontWeight.w800),
          ),
        ),
        const Gap(8),
        const Lab('Baytlar diyor ki', dark: true),
        const Gap(10),
        Text.rich(
          TextSpan(
            children: [
              hl('50 4B 03 04', size: 17),
              TextSpan(
                text: ' 14 00 08',
                style: mono(17, color: C.boneDim),
              ),
            ],
          ),
        ),
        const Gap(12),
        Text(
          'Bu bir ZIP paketi, PDF değil.',
          style: txt(17, color: C.bone, weight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _Onb2 extends StatelessWidget {
  const _Onb2();
  @override
  Widget build(BuildContext context) => FilmPanel(
    padding: const EdgeInsets.all(22),
    radius: 20,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1D3646),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 15, color: C.bone),
              const SizedBox(width: 6),
              Text(
                S.noInternet,
                style: txt(12, color: C.bone, weight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const Gap(40),
        const Center(
          child: Icon(Icons.phone_iphone_rounded, size: 84, color: C.scan),
        ),
        const Gap(20),
        Center(
          child: Text(
            'Yükleme yok · hesap yok · reklam yok',
            textAlign: TextAlign.center,
            style: txt(16, color: C.bone, weight: FontWeight.w600),
          ),
        ),
        const Gap(30),
      ],
    ),
  );
}

class _Onb3 extends StatelessWidget {
  const _Onb3();
  @override
  Widget build(BuildContext context) {
    Widget card(IconData i, String t, String s) => AppCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: C.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(i, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: txt(16, weight: FontWeight.w700)),
                Text(s, style: txt(13.5, color: C.dim)),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      children: [
        card(
          Icons.insert_drive_file_outlined,
          'Dosya seç',
          'Sistemin kendi seçicisi açılır',
        ),
        const Gap(12),
        card(
          Icons.ios_share_rounded,
          'Paylaş → DosyaRöntgen',
          'WhatsApp, Gmail, Dosyalar...',
        ),
      ],
    );
  }
}

class PermissionScreen extends ConsumerWidget {
  const PermissionScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Page(
      title: '',
      bar: false,
      children: [
        const Gap(28),
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: C.calmBg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.verified_user_outlined,
            color: C.calm,
            size: 30,
          ),
        ),
        const Gap(18),
        Text(
          S.permTitle,
          style: txt(26, weight: FontWeight.w800, height: 1.15, spacing: -0.3),
        ),
        const Gap(10),
        Text(S.permBody, style: txt(16, color: C.dim, height: 1.45)),
        const Gap(22),
        AppCard(
          child: Column(
            children: [
              for (var i = 0; i < S.permSteps.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: C.film,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: txt(
                            14,
                            color: C.bone,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              S.permSteps[i].$1,
                              style: txt(16, weight: FontWeight.w700),
                            ),
                            Text(
                              S.permSteps[i].$2,
                              style: txt(14, color: C.dim, height: 1.35),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        InfoNote(S.permNote),
      ],
      footer: Btn(
        S.permOk,
        onTap: () async {
          await Flags.markSeen(ref.read(prefsProvider));
          if (context.mounted) context.go('/home');
        },
      ),
    );
  }
}

/// Screen 08: explains the share path (Android intent, iOS sheet).
class ShareLandingScreen extends StatelessWidget {
  const ShareLandingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    Widget steps(String platform, List<String> items) => AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Pill(platform, tone: Tone.film),
          const Gap(10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.soft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: C.film,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'PDF',
                    style: mono(11, color: C.bone, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'kargo-bilgisi.pdf',
                    style: txt(15, weight: FontWeight.w700),
                  ),
                ),
                Text('6,8 MB', style: txt(13, color: C.dim)),
              ],
            ),
          ),
          const Gap(10),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}.',
                    style: mono(14, color: C.scan, weight: FontWeight.w800),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(items[i], style: txt(15, height: 1.35))),
                ],
              ),
            ),
        ],
      ),
    );
    return Page(
      title: S.shareMenu,
      children: [
        Text(
          S.shareLandTitle,
          style: txt(24, weight: FontWeight.w800, spacing: -0.2),
        ),
        const Gap(6),
        Text(S.shareLandBody, style: txt(16, color: C.dim)),
        const Gap(18),
        steps('Android', S.shareAndroidSteps),
        const Gap(12),
        steps('iOS', S.shareIosSteps),
        InfoNote(S.shareIosDemoNote),
      ],
    );
  }
}
