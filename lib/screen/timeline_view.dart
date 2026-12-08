// Scanning view: file card with the moving beam, then the 12 rows on a timeline rail.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui.dart';
import '../checks/all_checks.dart';
import '../checks/check.dart';
import 'palette.dart';
import 'scan_controller.dart';

class TimelineView extends ConsumerStatefulWidget {
  const TimelineView({super.key});
  @override
  ConsumerState<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends ConsumerState<TimelineView> {
  final _keys = List.generate(12, (_) => GlobalKey());

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(scanProvider);
    // Keep the running row on screen.
    ref.listen(scanProvider.select((v) => v.step), (_, n) {
      if (n >= _keys.length) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys[n].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 300),
            alignment: 0.5,
          );
        }
      });
    });
    return Column(
      children: [
        _FileCard(name: s.name, step: s.step),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              children: [
                for (var i = 0; i < allChecks.length; i++)
                  _TimelineRow(
                    key: _keys[i],
                    check: allChecks[i],
                    result: i < s.step && s.report != null
                        ? s.report!.results[i]
                        : null,
                    mode: i < s.step
                        ? _Mode.done
                        : (i == s.step ? _Mode.running : _Mode.waiting),
                    first: i == 0,
                    last: i == allChecks.length - 1,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum _Mode { done, running, waiting }

/// Dark card: document thumbnail with a beam sweeping up and down, name, progress bar.
class _FileCard extends StatefulWidget {
  const _FileCard({required this.name, required this.step});
  final String name;
  final int step;
  @override
  State<_FileCard> createState() => _FileCardState();
}

class _FileCardState extends State<_FileCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beam = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _beam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: C.film,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 54,
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              color: C.film2,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: C.filmLine),
            ),
            child: AnimatedBuilder(
              animation: _beam,
              builder: (_, _) => Stack(
                children: [
                  const Center(
                    child: Icon(
                      Icons.description_outlined,
                      color: C.boneDim,
                      size: 22,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 2 + _beam.value * 46,
                    child: Container(
                      height: 3,
                      decoration: const BoxDecoration(
                        color: C.scan,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x8CE8A53A),
                            blurRadius: 10,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.name.replaceAll(
                    RegExp(r'[\u202A-\u202E\u2066-\u2069]'),
                    '',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono(14, color: C.bone, weight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  'Kontrol ${widget.step.clamp(0, 12)} / 12',
                  style: mono(11.5, color: C.boneDim),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: widget.step / 12,
                    minHeight: 4,
                    backgroundColor: C.film2,
                    color: C.scan,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    super.key,
    required this.check,
    required this.result,
    required this.mode,
    required this.first,
    required this.last,
  });
  final Check check;
  final CheckResult? result;
  final _Mode mode;
  final bool first, last;

  @override
  Widget build(BuildContext context) {
    final gc = groupColor(check.group);
    final look = result == null ? null : statusLook(result!.status);
    final running = mode == _Mode.running;
    final waiting = mode == _Mode.waiting;

    final Color cardBg = look == null
        ? (running ? Colors.white : Colors.transparent)
        : (result!.status == CheckStatus.caught ||
                  result!.status == CheckStatus.warning
              ? look.bg
              : C.card);
    final Color cardLine = look == null
        ? (running ? gc : C.line)
        : (look.fg == P.green || look.fg == C.calm ? C.line : look.line);

    final sub = running
        ? 'Bakılıyor…'
        : waiting
        ? 'Sırada'
        : result!.shortTr;
    final subColor = look?.fg ?? C.dim;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Rail: a 3 px line with a 26 px circle on it.
          SizedBox(
            width: 26,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: first ? 18 : 0,
                  bottom: last ? null : 0,
                  height: last ? 18 : null,
                  child: Container(width: 3, color: look != null ? gc : C.line),
                ),
                Positioned(
                  top: 5,
                  child: _Node(
                    look: look,
                    status: result?.status,
                    running: running,
                    color: gc,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Opacity(
              opacity: waiting ? 0.8 : 1,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: cardLine, width: running ? 1.5 : 1),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: waiting ? Colors.white : gc,
                        borderRadius: BorderRadius.circular(10),
                        border: waiting
                            ? Border.all(
                                color: gc.withValues(alpha: 0.55),
                                width: 1.5,
                              )
                            : null,
                      ),
                      child: Icon(
                        groupIcon(check.group),
                        size: 19,
                        color: waiting
                            ? gc.withValues(alpha: 0.55)
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${check.number}  ',
                                  style: mono(
                                    11,
                                    color: C.dim,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text: check.titleTr,
                                  style: txt(
                                    13.5,
                                    weight: FontWeight.w600,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sub,
                            style: txt(
                              12,
                              color: subColor,
                              height: 1.35,
                              weight:
                                  look != null &&
                                      look.fg != P.green &&
                                      look.fg != C.calm
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Node extends StatelessWidget {
  const _Node({
    required this.look,
    required this.status,
    required this.running,
    required this.color,
  });
  final StatusLook? look;
  final CheckStatus? status;
  final bool running;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (look != null) {
      return Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(color: look!.fg, shape: BoxShape.circle),
        child: Icon(statusIcon(status!), size: 15, color: Colors.white),
      );
    }
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: running ? Colors.white : C.paper,
        shape: BoxShape.circle,
        border: Border.all(
          color: running ? color : const Color(0xFFC4BFB3),
          width: 2.5,
        ),
      ),
      child: running
          ? Padding(
              padding: const EdgeInsets.all(2),
              child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
            )
          : null,
    );
  }
}
