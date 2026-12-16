// Done view: summary card on top, then the 12 results grouped by CheckGroup.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
              _DoneFileCard(report: report),
              const Gap(12),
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

    // One card: a coloured band with one plain sentence, then the details.
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: look.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            color: look.fg,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(statusIcon(tone), size: 20, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        style: txt(
                          19,
                          color: Colors.white,
                          weight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        style: txt(
                          12.5,
                          color: Colors.white,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _CountBox('Takıldı', caught, CheckStatus.caught),
                    const SizedBox(width: 6),
                    _CountBox('Dikkat', warn, CheckStatus.warning),
                    const SizedBox(width: 6),
                    _CountBox(
                      'Geçti',
                      _count(CheckStatus.passed),
                      CheckStatus.passed,
                    ),
                    const SizedBox(width: 6),
                    _CountBox(
                      'Gerekmedi',
                      _count(CheckStatus.notNeeded),
                      CheckStatus.notNeeded,
                    ),
                  ],
                ),
                const Gap(12),
                const Lab('Neden?'),
                const Gap(4),
                for (final w in why)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('•  ', style: txt(14, height: 1.45)),
                        Expanded(child: Text(w, style: txt(14, height: 1.45))),
                      ],
                    ),
                  ),
                const Gap(8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: stuck == 0 ? C.soft : look.bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Ne yapmalı: ',
                          style: txt(
                            14,
                            weight: FontWeight.w700,
                            color: look.fg,
                            height: 1.45,
                          ),
                        ),
                        TextSpan(
                          text: advice,
                          style: txt(14, weight: FontWeight.w600, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                ),
                const Gap(10),
                // Full 64-character fingerprint; a tap copies it.
                Material(
                  color: C.soft,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: sha.isEmpty
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: sha));
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                const SnackBar(
                                  content: Text('Parmak izi kopyalandı'),
                                ),
                              );
                          },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Lab('Parmak izi · SHA-256'),
                              const Spacer(),
                              Text(
                                'dokun, kopyala',
                                style: txt(11, color: C.dim),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(sha, style: mono(13, weight: FontWeight.w700)),
                        ],
                      ),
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
  const _CountBox(this.label, this.count, this.status);
  final String label;
  final int count;
  final CheckStatus status;

  @override
  Widget build(BuildContext context) {
    final look = statusLook(status);
    final zero = count == 0;
    // Caught and warning boxes are solid so they stand out; the others are soft.
    final solid =
        !zero &&
        (status == CheckStatus.caught || status == CheckStatus.warning);
    final bg = zero ? C.soft : (solid ? look.fg : look.bg);
    final fg = zero ? C.dim : (solid ? Colors.white : look.fg);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: txt(21, color: fg, weight: FontWeight.w800, height: 1.1),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              style: txt(11, color: fg, weight: FontWeight.w700),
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

/// The file card at the top of the result: name, size and what it really is.
class _DoneFileCard extends StatelessWidget {
  const _DoneFileCard({required this.report});
  final ScanReport report;

  @override
  Widget build(BuildContext context) {
    final kb = (report.size / 1024).ceil();
    final size = kb >= 1024 ? '${(kb / 1024).toStringAsFixed(1)} MB' : '$kb KB';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: C.film,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 50,
            decoration: BoxDecoration(
              color: C.film2,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.description_outlined,
              size: 22,
              color: C.bone,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.displayName.replaceAll(invisibleNameChars, ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono(15, color: Colors.white, weight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  '$size · içi: ${report.realTypeLabelTr}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: txt(12, color: C.boneDim),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
