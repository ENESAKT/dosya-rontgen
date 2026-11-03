import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/models.dart';
import '../app/scan_service.dart';
import '../app/strings.dart';
import '../app/ui.dart';

const _stepTodo = [
  'Başlık baytları okunuyor',
  'Gerçek tür belirleniyor',
  'Paket içeriği listeleniyor',
  'Kurallar çalıştırılıyor',
  'Parmak izi hesaplanıyor',
];

class ScanningScreen extends ConsumerStatefulWidget {
  const ScanningScreen({super.key});
  @override
  ConsumerState<ScanningScreen> createState() => _ScanningState();
}

class _ScanningState extends ConsumerState<ScanningScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beam = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();
  bool _routed = false;

  @override
  void dispose() {
    _beam.dispose();
    super.dispose();
  }

  void _route(ScanState s) {
    if (_routed || !s.finished) return;
    _routed = true;
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      final r = s.result;
      if (r != null) ref.read(currentResultProvider.notifier).set(r);
      switch (s.error) {
        case ScanError.unreadable:
          context.pushReplacement('/hata/okunamadi');
        case ScanError.tooBig:
          context.pushReplacement('/hata/buyuk');
        case ScanError.encrypted:
          context.pushReplacement('/hata/sifreli');
        case ScanError.unknown:
          context.pushReplacement('/hata/bilinmeyen');
        case null:
          context.pushReplacement('/sonuc');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(scanProvider);
    ref.listen(scanProvider, (_, n) => _route(n));
    _route(s);
    final head = (s.headHex ?? '')
        .split(' ')
        .where((e) => e.isNotEmpty)
        .toList();
    final pct = (s.progress * 100).round();
    final ext = s.name.contains('.')
        ? s.name.split('.').last.toUpperCase()
        : '';
    return Scaffold(
      backgroundColor: C.film,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 64,
                child: Row(
                  children: [
                    const Expanded(child: Lab(S.scanning, dark: true)),
                    Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1D3646),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            size: 16,
                            color: C.bone,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            S.noInternet,
                            style: txt(
                              13,
                              color: C.bone,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.film2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: C.filmLine),
                    ),
                    child: Text(
                      '${ext.length > 4 ? ext.substring(0, 4) : ext}?',
                      style: mono(13, color: C.bone, weight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name.replaceAll(RegExp(r'[\u202A-\u202E]'), ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: txt(
                            22,
                            color: Colors.white,
                            weight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${fmtSize(s.size)} · ${s.origin}',
                          style: txt(15, color: C.boneDim),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(28),
              AspectRatio(
                aspectRatio: 1.67,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    decoration: BoxDecoration(
                      color: C.film2.withValues(alpha: .6),
                      border: Border.all(color: C.filmLine),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(painter: _GridLines()),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var row = 0; row < 4; row++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Text(
                                    [
                                      for (var i = 0; i < 8; i++)
                                        (row * 8 + i < head.length
                                            ? head[row * 8 + i]
                                            : '··'),
                                    ].join(' '),
                                    style: mono(
                                      17,
                                      color: const Color(0xFF6C8794),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        AnimatedBuilder(
                          animation: _beam,
                          builder: (_, __) => Align(
                            alignment: Alignment(0, -1 + 2 * _beam.value),
                            child: Container(
                              height: 3,
                              decoration: const BoxDecoration(
                                color: C.scan,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x88E8A53A),
                                    blurRadius: 14,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Gap(22),
              Row(
                children: [
                  Text(
                    '${S.stepOf} ${s.step.clamp(1, 5)} / 5',
                    style: txt(16, color: C.boneDim),
                  ),
                  const Spacer(),
                  Text(
                    '%$pct',
                    style: txt(
                      20,
                      color: Colors.white,
                      weight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const Gap(10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: s.progress,
                  minHeight: 8,
                  color: C.scan,
                  backgroundColor: C.film2,
                ),
              ),
              const Gap(18),
              Expanded(
                child: ListView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  children: [for (var i = 0; i < 5; i++) _stepRow(s, i)],
                ),
              ),
              Btn(
                S.cancel,
                kind: BtnKind.ghost,
                dark: true,
                onTap: () {
                  ref.read(scanProvider.notifier).cancel();
                  context.pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepRow(ScanState s, int i) {
    final done = i < s.stepLabels.length;
    final active = i == s.stepLabels.length && s.running;
    final label = done ? s.stepLabels[i] : _stepTodo[i];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: done
                ? const Icon(Icons.check_rounded, color: C.scan, size: 26)
                : active
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: C.bone,
                    ),
                  )
                : Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF3E5868),
                        width: 2,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: txt(
                19,
                color: done
                    ? C.bone
                    : (active ? Colors.white : const Color(0xFF55707E)),
                weight: active ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GridLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color(0x14CFE6EC)
      ..strokeWidth = 1;
    for (double y = 0; y < s.height; y += 6) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
