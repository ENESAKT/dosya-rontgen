import 'dart:io';

import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../app/history.dart';
import '../app/strings.dart';
import '../app/ui.dart';
import '../engine/verdict.dart';
import 'home.dart';

// ---- history (30/31) -------------------------------------------------------------------------

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});
  @override
  ConsumerState<HistoryScreen> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<HistoryScreen> {
  VerdictLevel? _filter;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(historyProvider);
    if (all.isEmpty) {
      return Page(
        title: S.history,
        back: false,
        children: [
          const Gap(60),
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: C.soft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.history_rounded, size: 38, color: C.dim),
            ),
          ),
          const Gap(22),
          Text(
            S.histEmptyTitle,
            textAlign: TextAlign.center,
            style: txt(24, weight: FontWeight.w800),
          ),
          const Gap(10),
          Text(
            S.histEmptyBody,
            textAlign: TextAlign.center,
            style: txt(16, color: C.dim, height: 1.45),
          ),
        ],
      );
    }
    final list = _filter == null
        ? all
        : all.where((r) => r.level == _filter).toList();
    return Page(
      title: S.history,
      back: false,
      actions: [
        TextButton(
          onPressed: () => ref.read(historyProvider.notifier).clear(),
          child: Text(
            S.clearHistory,
            style: txt(14, color: C.red, weight: FontWeight.w700),
          ),
        ),
      ],
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(
                S.filterAll,
                _filter == null,
                () => setState(() => _filter = null),
              ),
              _chip(
                S.filterRed,
                _filter == VerdictLevel.kirmizi,
                () => setState(() => _filter = VerdictLevel.kirmizi),
              ),
              _chip(
                S.filterCaution,
                _filter == VerdictLevel.dikkat,
                () => setState(() => _filter = VerdictLevel.dikkat),
              ),
              _chip(
                S.filterClean,
                _filter == VerdictLevel.bulunamadi,
                () => setState(() => _filter = VerdictLevel.bulunamadi),
              ),
            ],
          ),
        ),
        const Gap(14),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            children: [
              for (var i = 0; i < list.length; i++)
                Dismissible(
                  key: ValueKey(
                    '${list[i].scannedAt.microsecondsSinceEpoch}-${list[i].sha256}',
                  ),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: C.red,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.white,
                    ),
                  ),
                  onDismissed: (_) =>
                      ref.read(historyProvider.notifier).remove(list[i]),
                  child: HistoryRow(list[i], divider: i < list.length - 1),
                ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('Bu filtrede kayıt yok.'),
                ),
            ],
          ),
        ),
        const InfoNote(
          'Yalnız ad, boyut, parmak izi ve karar saklanır. Dosya içeriği saklanmaz.',
        ),
      ],
    );
  }

  Widget _chip(String t, bool on, VoidCallback tap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: InkWell(
      onTap: tap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? C.film : C.soft,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          t,
          style: txt(14, color: on ? C.bone : C.ink, weight: FontWeight.w700),
        ),
      ),
    ),
  );
}

// ---- errors (34-37) --------------------------------------------------------------------------

class ErrorScreen extends ConsumerWidget {
  const ErrorScreen({super.key, required this.kind});
  final String kind;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (icon, title, body, tone) = switch (kind) {
      'buyuk' => (
        Icons.straighten_rounded,
        S.errBigTitle,
        S.errBigBody,
        C.amber,
      ),
      'sifreli' => (
        Icons.lock_outline_rounded,
        S.errEncTitle,
        S.errEncBody,
        C.amber,
      ),
      'bilinmeyen' => (
        Icons.help_outline_rounded,
        S.errUnkTitle,
        S.errUnkBody,
        C.calm,
      ),
      _ => (
        Icons.error_outline_rounded,
        S.errUnreadableTitle,
        S.errUnreadableBody,
        C.red,
      ),
    };
    return Page(
      title: S.result,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (kind == 'okunamadi') ...[
            Btn(S.errReselect, onTap: () => context.go('/home')),
            const Gap(10),
          ],
          Btn(
            S.ok,
            kind: kind == 'okunamadi' ? BtnKind.ghost : BtnKind.primary,
            onTap: () => context.go('/home'),
          ),
        ],
      ),
      children: [
        const Gap(40),
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 40, color: tone),
          ),
        ),
        const Gap(22),
        Text(
          title,
          textAlign: TextAlign.center,
          style: txt(24, weight: FontWeight.w800),
        ),
        const Gap(10),
        Text(
          body,
          textAlign: TextAlign.center,
          style: txt(16, color: C.dim, height: 1.45),
        ),
      ],
    );
  }
}

// ---- settings (38) ---------------------------------------------------------------------------

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsProvider);
    final save = Flags.saveHistory(prefs);
    return Page(
      title: S.settings,
      back: false,
      children: [
        const SectionLabel(S.scanSection),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            children: [
              _row(
                S.depthLimit,
                S.depthLimitSub,
                trailing: Text(
                  '256 MB',
                  style: mono(14, weight: FontWeight.w700),
                ),
              ),
              const Divider(height: 1, color: C.line),
              _row(
                S.deleteShared,
                S.deleteSharedSub,
                trailing: const Icon(
                  Icons.lock_outline_rounded,
                  size: 20,
                  color: C.dim,
                ),
              ),
            ],
          ),
        ),
        const SectionLabel(S.historySection),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: _row(
            S.saveHistory,
            S.saveHistorySub,
            trailing: Switch(
              value: save,
              activeThumbColor: Colors.white,
              activeTrackColor: C.film,
              onChanged: (v) async {
                await Flags.setSaveHistory(prefs, v);
                if (!v) ref.read(historyProvider.notifier).clear();
                setState(() {});
              },
            ),
          ),
        ),
        const SectionLabel(S.looks),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: _row(
            S.language,
            null,
            trailing: Text(
              'Türkçe',
              style: txt(15, color: C.dim, weight: FontWeight.w600),
            ),
          ),
        ),
        const SectionLabel(S.links),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            children: [
              _row(S.privacy, null, onTap: () => context.push('/gizlilik')),
              const Divider(height: 1, color: C.line),
              _row(
                S.aboutLicenses,
                null,
                onTap: () => context.push('/hakkinda'),
              ),
              const Divider(height: 1, color: C.line),
              _row(
                S.ownKey
                    .split(' ')
                    .take(3)
                    .join(' ')
                    .replaceAll('Kendi', 'Kendi'),
                'İsteğe bağlı',
                onTap: () => context.push('/vt-key'),
              ),
            ],
          ),
        ),
        const Gap(22),
        Btn(
          S.deleteAll,
          kind: BtnKind.danger,
          onTap: () => context.push('/veri-sil'),
        ),
      ],
    );
  }

  Widget _row(String t, String? sub, {Widget? trailing, VoidCallback? onTap}) =>
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t, style: txt(16.5, weight: FontWeight.w700)),
                    if (sub != null) Text(sub, style: txt(13.5, color: C.dim)),
                  ],
                ),
              ),
              trailing ??
                  (onTap != null
                      ? const Icon(Icons.chevron_right_rounded)
                      : const SizedBox.shrink()),
            ],
          ),
        ),
      );
}

// ---- privacy (39) ----------------------------------------------------------------------------

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) => Page(
    title: S.privacy,
    children: [
      Text(S.privacyIntro, style: txt(16, color: C.dim, height: 1.45)),
      const Gap(16),
      for (final (a, b) in S.privacyItems)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    color: C.calm,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a, style: txt(16.5, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(b, style: txt(14.5, color: C.dim, height: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      AppCard(
        color: C.calmBg,
        border: const Color(0xFFBCD5DD),
        child: Text(S.privacyVt, style: txt(15, height: 1.45)),
      ),
    ],
  );
}

// ---- about (40) ------------------------------------------------------------------------------

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) => Page(
    title: S.aboutSection,
    children: [
      const Gap(10),
      const Center(child: LogoMarkBox()),
      const Gap(14),
      Center(
        child: Text(S.appName, style: txt(26, weight: FontWeight.w800)),
      ),
      const Gap(4),
      Center(
        child: Text('Sürüm 1.0.0 · demo', style: txt(14, color: C.dim)),
      ),
      const Gap(16),
      Text(
        S.aboutBody,
        textAlign: TextAlign.center,
        style: txt(16, height: 1.45),
      ),
      const SectionLabel(S.team),
      KeyValueCard([(S.team, S.teamNames)]),
      const Gap(14),
      AppCard(
        color: C.amberBg,
        border: const Color(0xFFEBD9A4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(S.notAvTitle, style: txt(16.5, weight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(S.notAvBody, style: txt(15, height: 1.45)),
          ],
        ),
      ),
      const Gap(14),
      AppCard(
        onTap: () => showLicensePage(
          context: context,
          applicationName: S.appName,
          applicationVersion: '1.0.0',
        ),
        child: Row(
          children: [
            const Icon(Icons.description_outlined),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                S.licenses,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
      const InfoNote(S.sources),
    ],
  );
}

class LogoMarkBox extends StatelessWidget {
  const LogoMarkBox({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 72,
    height: 72,
    decoration: BoxDecoration(
      color: C.film,
      borderRadius: BorderRadius.circular(20),
    ),
    child: const Icon(Icons.search_rounded, color: C.scan, size: 36),
  );
}

// ---- delete data (41) ------------------------------------------------------------------------

class DeleteDataScreen extends ConsumerWidget {
  const DeleteDataScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Page(
    title: S.deleteTitle,
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Btn(
          S.deleteConfirm,
          kind: BtnKind.danger,
          onTap: () => _confirm(context, ref),
        ),
        const Gap(10),
        Btn(S.cancel, kind: BtnKind.ghost, onTap: () => context.pop()),
      ],
    ),
    children: [
      Text(S.deleteBody, style: txt(16, height: 1.45)),
      const Gap(16),
      KeyValueCard([
        (S.deleteHistory, '${ref.watch(historyProvider).length} kayıt'),
        (S.deleteSettings, 'Tercihler'),
        (S.deleteTemp, 'Örnek kopyaları'),
      ]),
      const InfoNote(S.deleteWarn),
    ],
  );

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(S.deleteTitle),
        content: const Text(S.deleteWarn),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text(S.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text(S.deleteConfirm, style: TextStyle(color: C.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    ref.read(historyProvider.notifier).clear();
    await Flags.clearAll(ref.read(prefsProvider));
    try {
      final dir = await getTemporaryDirectory();
      for (final f in dir.listSync()) {
        if (f is File && f.path.contains('rontgen-')) f.deleteSync();
      }
    } catch (_) {}
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text(S.deleteDone),
          duration: Duration(seconds: 2),
        ),
      );
    context.go('/home');
  }
}
