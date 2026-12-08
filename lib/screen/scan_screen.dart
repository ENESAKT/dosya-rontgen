// The only screen: header on top, and one of idle / timeline / result below.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui.dart';
import 'file_actions.dart';
import 'idle_view.dart';
import 'result_view.dart';
import 'scan_controller.dart';
import 'timeline_view.dart';

class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});
  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  void Function()? _stopListening;

  @override
  void initState() {
    super.initState();
    // Android share / open-with starts a scan.
    _stopListening = listenForSharedFiles(ref);
  }

  @override
  void dispose() {
    _stopListening?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(scanProvider);
    final body = switch (s.phase) {
      Phase.idle => const IdleView(),
      Phase.scanning => const TimelineView(),
      Phase.done => const ResultView(),
      Phase.error => _ErrorView(message: s.error ?? ''),
    };
    return Scaffold(
      backgroundColor: C.paper,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _Header(),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox(
        height: 54,
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: C.film,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(
                Icons.document_scanner_outlined,
                size: 13,
                color: C.bone,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'DosyaRöntgen',
              style: txt(17, weight: FontWeight.w700, spacing: -0.2),
            ),
            const Spacer(),
            const Pill('Cihazda çalışır', tone: Tone.calm, height: 24),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends ConsumerWidget {
  const _ErrorView({required this.message});
  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        14 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 48,
                    color: C.amber,
                  ),
                  const Gap(12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: txt(15, height: 1.45),
                  ),
                ],
              ),
            ),
          ),
          Btn(
            'Başka dosya seç',
            kind: BtnKind.accent,
            onTap: () => ref.read(scanProvider.notifier).reset(),
          ),
        ],
      ),
    );
  }
}
