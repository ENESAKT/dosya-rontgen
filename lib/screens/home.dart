import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/actions.dart';
import '../app/history.dart';
import '../app/models.dart';
import '../app/scan_service.dart';
import '../app/strings.dart';
import '../app/ui.dart';
import '../engine/verdict.dart';
import 'intro.dart';

Color levelColor(VerdictLevel l) => switch (l) {
  VerdictLevel.kirmizi => C.red,
  VerdictLevel.dikkat => C.scan,
  VerdictLevel.bulunamadi => C.calm,
};

void openResult(BuildContext context, WidgetRef ref, ScanResult r) {
  ref.read(currentResultProvider.notifier).set(r);
  context.push('/sonuc');
}

class HistoryRow extends ConsumerWidget {
  const HistoryRow(this.r, {super.key, this.sub, this.divider = true});
  final ScanResult r;
  final String? sub;
  final bool divider;
  @override
  Widget build(BuildContext context, WidgetRef ref) => InkWell(
    onTap: () => openResult(context, ref, r),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: divider
            ? const Border(bottom: BorderSide(color: C.line))
            : null,
      ),
      child: Row(
        children: [
          Dot(levelColor(r.level)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _plain(r.displayName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: txt(17, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  sub ??
                      '${fmtSize(r.size)} · ${fmtWhen(r.scannedAt)} · ${levelLabel(r.level)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: txt(13.5, color: C.dim),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: C.ink),
        ],
      ),
    ),
  );
}

String _plain(String n) => n
    .replaceAll(RegExp(r'[\u202A-\u202E\u2066-\u2069]'), '')
    .replaceAll(RegExp(r' {2,}'), ' ');

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        SizedBox(
          height: 64,
          child: Row(
            children: [
              const LogoMark(size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  S.appName,
                  style: txt(21, weight: FontWeight.w800, spacing: -0.2),
                ),
              ),
              const Pill(
                S.onDevice,
                tone: Tone.calm,
                icon: Icons.check_rounded,
                height: 32,
              ),
            ],
          ),
        ),
        const Gap(4),
        FilmPanel(
          padding: const EdgeInsets.all(24),
          radius: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Lab(S.homeKicker, dark: true),
              const Gap(16),
              Text(
                S.homeTitle,
                style: txt(
                  30,
                  color: Colors.white,
                  weight: FontWeight.w800,
                  height: 1.1,
                  spacing: -0.5,
                ),
              ),
              const Gap(12),
              Text(S.homeBody, style: txt(16.5, color: C.boneDim, height: 1.4)),
              const Gap(22),
              Btn(
                S.pickFile,
                kind: BtnKind.accent,
                icon: Icons.insert_drive_file_outlined,
                onTap: () => pickAndScan(context, ref),
              ),
            ],
          ),
        ),
        const Gap(14),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: C.soft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.ios_share_rounded),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.shareTitle,
                          style: txt(18, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          S.shareBody,
                          style: txt(15, color: C.dim, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(12),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Pill(S.shareAndroid, height: 32),
                  Pill(S.shareIos, height: 32),
                ],
              ),
              const Gap(12),
              InkWell(
                onTap: () => context.push('/paylas'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      S.stepByStep,
                      style: txt(16, color: C.calm, weight: FontWeight.w700),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: C.calm),
                  ],
                ),
              ),
            ],
          ),
        ),
        SectionLabel(
          S.recent,
          trailing: history.isEmpty
              ? null
              : InkWell(
                  onTap: () => context.go('/gecmis'),
                  child: Text(
                    S.all,
                    style: txt(15, color: C.calm, weight: FontWeight.w700),
                  ),
                ),
        ),
        if (history.isEmpty)
          AppCard(
            child: Column(
              children: [
                const Gap(8),
                const Icon(Icons.inbox_outlined, size: 40, color: C.dim),
                const Gap(8),
                Text(S.noScansTitle, style: txt(18, weight: FontWeight.w700)),
                const Gap(4),
                Text(S.noScansBody, style: txt(15, color: C.dim)),
                const Gap(8),
              ],
            ),
          )
        else
          for (var i = 0; i < history.take(3).length; i++)
            HistoryRow(history[i], divider: i < history.take(3).length - 1),
        const Gap(14),
        AppCard(
          onTap: () => context.push('/ornekler'),
          child: Row(
            children: [
              const Icon(Icons.science_outlined, size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(S.trySamples, style: txt(17, weight: FontWeight.w700)),
                    Text(
                      '${samples.length} ${S.samplesSub}',
                      style: txt(14, color: C.dim),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ],
    );
  }
}

class SamplesScreen extends ConsumerWidget {
  const SamplesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Page(
      title: S.samples,
      children: [
        AppCard(
          color: C.calmBg,
          border: const Color(0xFFBCD5DD),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_rounded, color: C.calm, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      S.samplesAllHarmless,
                      style: txt(18, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(S.samplesBody, style: txt(15.5, height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        ),
        SectionLabel('${samples.length} örnek'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            children: [
              for (var i = 0; i < samples.length; i++)
                InkWell(
                  onTap: () => scanSample(context, ref, samples[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: i < samples.length - 1
                          ? const Border(bottom: BorderSide(color: C.line))
                          : null,
                    ),
                    child: Row(
                      children: [
                        Dot(switch (samples[i].expect) {
                          'kirmizi' => C.red,
                          'dikkat' => C.scan,
                          _ => C.calm,
                        }),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _plain(samples[i].title),
                                style: txt(17, weight: FontWeight.w700),
                              ),
                              Text(
                                samples[i].sub,
                                style: txt(14, color: C.dim),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Pill(
                          samples[i].tag,
                          tone: switch (samples[i].expect) {
                            'kirmizi' => Tone.red,
                            'dikkat' => Tone.amber,
                            _ => Tone.calm,
                          },
                          height: 30,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const InfoNote(S.samplesFoot),
      ],
    );
  }
}

class HowScreen extends StatelessWidget {
  const HowScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            SizedBox(
              height: 52,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(S.how, style: txt(17, weight: FontWeight.w700)),
                ),
              ),
            ),
            FilmPanel(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Lab(S.howOneImage, dark: true),
                  const Gap(14),
                  Text(
                    S.howTag,
                    style: txt(13, color: C.boneDim, weight: FontWeight.w700),
                  ),
                  const Gap(6),
                  Text.rich(
                    TextSpan(
                      style: txt(
                        22,
                        color: Colors.white,
                        weight: FontWeight.w700,
                      ),
                      children: [
                        const TextSpan(text: 'kargo-bilgisi'),
                        TextSpan(
                          text: '.pdf',
                          style: txt(
                            22,
                            color: C.scan,
                            weight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(S.howTagNote, style: txt(14, color: C.boneDim)),
                  const Gap(16),
                  Text(
                    S.howBytes,
                    style: txt(13, color: C.boneDim, weight: FontWeight.w700),
                  ),
                  const Gap(8),
                  Text.rich(TextSpan(children: [hl('50 4B 03 04', size: 20)])),
                  const Gap(6),
                  Text(S.howBytesNote, style: txt(14, color: C.boneDim)),
                  const Gap(14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: C.film2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: C.filmLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final t in S.howTable)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(t, style: mono(13, color: C.bone)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SectionLabel(S.howFourSteps),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                children: [
                  for (var i = 0; i < S.howSteps.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        border: i < 3
                            ? const Border(bottom: BorderSide(color: C.line))
                            : null,
                      ),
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
                                  S.howSteps[i].$1,
                                  style: txt(16, weight: FontWeight.w700),
                                ),
                                Text(
                                  S.howSteps[i].$2,
                                  style: txt(14, color: C.dim),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Gap(14),
            AppCard(
              onTap: () => context.push('/ornekler'),
              child: Row(
                children: [
                  const Icon(Icons.science_outlined),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      S.trySamples,
                      style: txt(17, weight: FontWeight.w700),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            SectionLabel(S.notLooking),
            AppCard(
              color: C.amberBg,
              border: const Color(0xFFEBD9A4),
              child: Text(S.notLookingBody, style: txt(15, height: 1.45)),
            ),
          ],
        );
      },
    );
  }
}
