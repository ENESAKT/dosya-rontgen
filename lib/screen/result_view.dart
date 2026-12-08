// Done view: summary card on top, then the 12 results grouped by CheckGroup.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui.dart';
import '../checks/all_checks.dart';
import '../checks/check.dart';
import 'palette.dart';
import 'scan_controller.dart';

const _cleanBecause =
    'Adı ve içi uyuşuyor; çalışan kod ya da gizli bağlantı bulunmadı.';
const _cleanAdvice =
    'Bu bir virüs taraması değil. Tanımadığın biri gönderdiyse yine dikkatli ol.';

class ResultView extends ConsumerWidget {
  const ResultView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(scanProvider).report;
    if (report == null) return const SizedBox.shrink();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              _SummaryCard(report: report),
              const Gap(14),
              for (final g in CheckGroup.values)
                _GroupTable(group: g, results: report.results),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            14 + MediaQuery.of(context).padding.bottom,
          ),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: C.ink,
                side: const BorderSide(color: C.ink, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () => ref.read(scanProvider.notifier).reset(),
              child: Text(
                'Başka dosya seç',
                style: txt(16, weight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.report});
  final ScanReport report;

  int _count(CheckStatus s) =>
      report.results.where((r) => r.status == s).length;

  @override
  Widget build(BuildContext context) {
    final caught = _count(CheckStatus.caught);
    final warn = _count(CheckStatus.warning);
    final stuck = caught + warn;
    final tone = caught > 0
        ? CheckStatus.caught
        : (warn > 0 ? CheckStatus.warning : CheckStatus.passed);
    final look = statusLook(tone);
    final headline = caught > 0
        ? 'Bu dosyayı açma'
        : warn > 0
        ? 'Dikkatli ol'
        : 'Kırmızı bayrak bulunamadı';
    final sub = stuck == 0
        ? '12 kontrolün hiçbirinde takılmadı'
        : "12 kontrolden $stuck'${_suffix(stuck)} takıldı";

    final flagged = report.results
        .where(
          (r) =>
              r.status == CheckStatus.caught || r.status == CheckStatus.warning,
        )
        .toList();
    final why = stuck == 0
        ? [_cleanBecause]
        : [for (final r in flagged.take(2)) r.becauseTr];
    final advice = stuck == 0 ? _cleanAdvice : flagged.first.adviceTr;

    final sha = report.sha256 ?? '';
    final print = sha.length >= 12
        ? '${sha.substring(0, 8)}…${sha.substring(sha.length - 4)}'
        : sha;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: look.bg,
        borderRadius: BorderRadius.circular(16),
        border: Border(
          left: BorderSide(color: look.fg, width: 6),
          top: BorderSide(color: look.line),
          right: BorderSide(color: look.line),
          bottom: BorderSide(color: look.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            report.displayName.replaceAll(
              RegExp(r'[\u202A-\u202E\u2066-\u2069]'),
              '',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono(12, color: C.dim, weight: FontWeight.w600),
          ),
          const Gap(6),
          Text(
            headline,
            style: txt(
              18,
              color: look.fg,
              weight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const Gap(3),
          Text(
            sub,
            style: mono(12, color: look.fg, weight: FontWeight.w600),
          ),
          const Gap(12),
          Row(
            children: [
              _CountBox('Takıldı', caught, C.red),
              const SizedBox(width: 6),
              _CountBox('Dikkat', warn, C.amber),
              const SizedBox(width: 6),
              _CountBox('Geçti', _count(CheckStatus.passed), P.green),
              const SizedBox(width: 6),
              _CountBox('Gerekmedi', _count(CheckStatus.notNeeded), C.calm),
            ],
          ),
          const Gap(12),
          Text('Neden?', style: txt(13, weight: FontWeight.w700)),
          const Gap(4),
          for (final w in why)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: txt(13.5, height: 1.45)),
                  Expanded(child: Text(w, style: txt(13.5, height: 1.45))),
                ],
              ),
            ),
          const Gap(8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Ne yapmalı: ',
                  style: txt(
                    13.5,
                    weight: FontWeight.w700,
                    color: look.fg,
                    height: 1.45,
                  ),
                ),
                TextSpan(text: advice, style: txt(13.5, height: 1.45)),
              ],
            ),
          ),
          const Gap(10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Lab('Parmak izi'),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(print, style: mono(13, weight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    Text('dosyanın kimliği', style: txt(11, color: C.dim)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Turkish suffix for the number before "'sinde" is not needed: we write "N'sinde" style via a small table.
  String _suffix(int n) => const {
    1: 'inde',
    2: 'sinde',
    3: 'ünde',
    4: 'ünde',
    5: 'inde',
    6: 'sında',
    7: 'sinde',
    8: 'inde',
    9: 'unda',
    10: 'unda',
    11: 'inde',
    12: 'sinde',
  }[n]!;
}

class _CountBox extends StatelessWidget {
  const _CountBox(this.label, this.count, this.color);
  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final zero = count == 0;
    final c = zero ? C.dim : color;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: zero ? C.soft : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: zero ? C.line : color.withValues(alpha: 0.4),
          ),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: txt(20, color: c, weight: FontWeight.w800, height: 1.1),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              style: txt(10.5, color: c, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// One band (group name) with its rows.
class _GroupTable extends StatelessWidget {
  const _GroupTable({required this.group, required this.results});
  final CheckGroup group;
  final List<CheckResult> results;

  @override
  Widget build(BuildContext context) {
    final rows = results.where((r) => r.group == group).toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    final gc = groupColor(group);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.line),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: gc,
            child: Row(
              children: [
                Icon(groupIcon(group), size: 16, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  group.labelTr,
                  style: txt(13, color: Colors.white, weight: FontWeight.w700),
                ),
              ],
            ),
          ),
          for (var i = 0; i < rows.length; i++)
            _ResultRow(rows[i], first: i == 0),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.r, {required this.first});
  final CheckResult r;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final look = statusLook(r.status);
    final flagged =
        r.status == CheckStatus.caught || r.status == CheckStatus.warning;

    // The explanation lines. Every row always shows them.
    final lines = <(String, String)>[
      if (flagged) ...[
        ('Burada şu var: ', r.foundTr),
        ('Bu yüzden takıldı: ', r.becauseTr),
        ('Ne yapmalı: ', r.adviceTr),
      ] else if (r.status == CheckStatus.passed)
        ('Neden geçti: ', r.whyTr)
      else
        ('Neden gerekmedi: ', r.whyTr),
    ];

    return Container(
      decoration: BoxDecoration(
        border: first ? null : const Border(top: BorderSide(color: C.line)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${r.number}',
                style: mono(12, color: C.dim, weight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  r.titleTr,
                  style: txt(13, weight: FontWeight.w600, height: 1.25),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: flagged ? look.fg : look.bg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  look.label,
                  style: txt(
                    11,
                    weight: FontWeight.w700,
                    color: flagged ? Colors.white : look.fg,
                  ),
                ),
              ),
            ],
          ),
          const Gap(8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: look.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: look.fg, width: 5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < lines.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 5),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: lines[i].$1,
                            style: txt(
                              12.5,
                              color: look.fg,
                              weight: FontWeight.w700,
                              height: 1.45,
                            ),
                          ),
                          TextSpan(
                            text: lines[i].$2,
                            style: txt(12.5, height: 1.45),
                          ),
                        ],
                      ),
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
