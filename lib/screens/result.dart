import 'package:flutter/material.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dart:io';

import '../app/models.dart';
import '../app/scan_service.dart';
import '../app/strings.dart';
import '../app/ui.dart';
import '../engine/filename_tricks.dart';
import '../engine/verdict.dart';

// ---- helpers ---------------------------------------------------------------------------------

final _bidi = RegExp(r'[\u202A-\u202E\u2066-\u2069\u200B-\u200F\uFEFF]');
String plainName(String n) =>
    n.replaceAll(_bidi, '').replaceAll(RegExp(r' {2,}'), ' ');

Tone sevTone(Severity s) => s == Severity.high
    ? Tone.red
    : (s == Severity.info ? Tone.calm : Tone.amber);
String sevLabel(Severity s) => switch (s) {
  Severity.high => S.high,
  Severity.medium => S.mid,
  Severity.low => S.low,
  Severity.info => 'Bilgi',
};

String firstSentence(String s) {
  final i = s.indexOf(RegExp(r'[.!?]( |$)'));
  final t = i < 0 ? s : s.substring(0, i + 1);
  return t.length > 90 ? '${t.substring(0, 88)}…' : t;
}

ScanResult? _cur(WidgetRef ref) => ref.watch(currentResultProvider);

final _hexRe = RegExp(r'^([0-9A-Fa-f]{2})( [0-9A-Fa-f]{2})*$');

List<String> _bytesOf(String hex) =>
    hex.trim().isEmpty ? <String>[] : hex.trim().split(RegExp(r'\s+'));

/// Hex dump rows (8 bytes per row) with the first [hi] bytes highlighted.
Widget hexRows(List<String> bytes, {int hi = 0, int start = 0}) {
  final rows = <Widget>[];
  for (var r = 0; r * 8 < bytes.length; r++) {
    final chunk = bytes.skip(r * 8).take(8).toList();
    final spans = <InlineSpan>[];
    for (var i = 0; i < chunk.length; i++) {
      final isHi = r * 8 + i < hi;
      spans.add(
        isHi
            ? hl(chunk[i])
            : TextSpan(
                text: chunk[i],
                style: mono(12.5, color: C.bone),
              ),
      );
      if (i < chunk.length - 1) {
        spans.add(TextSpan(text: ' ', style: mono(12.5)));
      }
    }
    final ascii = chunk.map((b) {
      final v = int.tryParse(b, radix: 16) ?? 46;
      return v >= 32 && v < 127 ? String.fromCharCode(v) : '.';
    }).join();
    rows.add(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Text(
              (start + r * 8).toRadixString(16).padLeft(4, '0').toUpperCase(),
              style: mono(12.5, color: C.boneDim),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text.rich(TextSpan(children: spans), maxLines: 1)),
            const SizedBox(width: 8),
            Text(ascii, style: mono(12.5, color: C.boneDim)),
          ],
        ),
      ),
    );
  }
  return Column(children: rows);
}

String expectedHeader(String ext) => switch (ext) {
  'pdf' => '25 50 44 46 2D 31 2E 37 0A',
  'png' => '89 50 4E 47 0D 0A 1A 0A',
  'jpg' || 'jpeg' => 'FF D8 FF E0 00 10 4A 46',
  'gif' => '47 49 46 38 39 61',
  'zip' ||
  'docx' ||
  'xlsx' ||
  'pptx' ||
  'apk' ||
  'jar' => '50 4B 03 04 14 00 06 00',
  'doc' || 'xls' || 'ppt' => 'D0 CF 11 E0 A1 B1 1A E1',
  'exe' || 'dll' || 'scr' => '4D 5A 90 00 03 00 00 00',
  _ => '',
};

// ---- result ----------------------------------------------------------------------------------

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = _cur(ref);
    if (r == null) return const Scaffold(body: SizedBox.shrink());
    final lvl = r.level;
    final (bg, fg, icon, title, sub, border) = switch (lvl) {
      VerdictLevel.kirmizi => (
        C.red,
        Colors.white,
        Icons.flag_outlined,
        S.redTitle,
        '${r.findings.where((f) => f.severity != Severity.info).length} bulgu, ${r.seriousCount}\'si ciddi. Bu dosyayı açma.',
        C.red,
      ),
      VerdictLevel.dikkat => (
        C.scan,
        const Color(0xFF1B1304),
        Icons.warning_amber_rounded,
        S.cautionTitle,
        '${r.findings.where((f) => f.severity != Severity.info).length} bulgu. Kaynağını biliyorsan açabilirsin.',
        C.scan,
      ),
      VerdictLevel.bulunamadi => (
        C.calmBg,
        const Color(0xFF10303B),
        Icons.visibility_outlined,
        S.cleanTitle,
        S.cleanSub,
        const Color(0xFFBCD5DD),
      ),
    };
    final real = shortType(r.realTypeId);
    final claimed = r.claimedExt.isEmpty ? '?' : r.claimedExt.toUpperCase();
    final differs = r.mismatch || r.hasFinding('name.');
    final headBytes = _bytesOf(r.headHex ?? '');
    final mm = r.finding('type.mismatch');
    final shownHex =
        mm?.evidence.bytesHex ??
        (headBytes.length >= 4
            ? headBytes.take(4).join(' ')
            : headBytes.join(' '));
    final base = plainName(r.displayName);
    final dot = base.lastIndexOf('.');
    final stem = dot > 0 ? base.substring(0, dot) : base;
    final extPart = dot > 0 ? base.substring(dot) : '';

    final reasons = r.sorted;
    final Widget lower = switch (lvl) {
      VerdictLevel.kirmizi => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel(S.topReasons),
          for (final f in reasons.take(3)) _reasonRow(context, r, f),
          if (r.entries.isNotEmpty) ...[const Gap(10), _archiveLink(context)],
        ],
      ),
      VerdictLevel.dikkat => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel(S.whyCaution),
          for (final f in reasons.take(4)) _reasonRow(context, r, f),
          if (r.entries.isNotEmpty) ...[const Gap(10), _archiveLink(context)],
        ],
      ),
      VerdictLevel.bulunamadi => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel(S.looked),
          KeyValueCard([
            ('Ad ile içerik', 'Uyuşuyor'),
            ('Çift uzantı, ters yazı hilesi', 'Yok'),
            ('Tür: ${r.realTypeLabel.split(' (').first}', 'Tanındı'),
          ]),
          const InfoNote(S.notLookedClean),
          if (r.entries.isNotEmpty) ...[const Gap(10), _archiveLink(context)],
        ],
      ),
    };

    return Page(
      title: S.result,
      actions: [
        IconButton(
          onPressed: () => context.push('/parmak-izi'),
          icon: const Icon(Icons.fingerprint_rounded),
        ),
      ],
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            S.notAv,
            textAlign: TextAlign.center,
            style: txt(13, color: C.dim),
          ),
          const Gap(10),
          switch (lvl) {
            VerdictLevel.kirmizi => Btn(
              S.allFindings,
              onTap: () => context.push('/bulgular'),
            ),
            VerdictLevel.dikkat => Btn(
              S.seeEvidence,
              onTap: () => showEvidence(context, r, reasons.first),
            ),
            VerdictLevel.bulunamadi => Btn(
              S.seeFingerprint,
              onTap: () => context.push('/parmak-izi'),
            ),
          },
        ],
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 34, color: fg),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: txt(
                        24,
                        color: fg,
                        weight: FontWeight.w800,
                        spacing: -0.3,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(sub, style: txt(16, color: fg, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Gap(14),
        FilmPanel(
          padding: const EdgeInsets.all(18),
          radius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Lab(S.xray, dark: true),
              const Gap(14),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _cmpCell(
                        S.nameLabel,
                        claimed,
                        null,
                        false,
                        nameSpan: TextSpan(
                          children: [
                            TextSpan(
                              text: stem.length > 14
                                  ? '${stem.substring(0, 13)}…'
                                  : stem,
                            ),
                            TextSpan(
                              text: extPart,
                              style: txt(
                                15,
                                color: C.scan,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: Text(
                          differs ? '≠' : '=',
                          style: txt(
                            26,
                            color: C.scan,
                            weight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _cmpCell(
                        S.contentLabel,
                        real,
                        r.realTypeLabel.split(' (').first,
                        differs,
                      ),
                    ),
                  ],
                ),
              ),
              const Gap(14),
              if (shownHex.isNotEmpty)
                Text.rich(
                  TextSpan(
                    style: txt(16, color: C.bone, height: 1.7),
                    children: [
                      const TextSpan(text: 'Dosya '),
                      hl(shownHex, size: 14),
                      TextSpan(
                        text:
                            ' ile başlıyor: ${differs ? 'bu bir ${r.realTypeLabel}.' : 'gerçekten bir ${r.realTypeLabel.split(' (').first}.'}',
                      ),
                    ],
                  ),
                )
              else
                Text(
                  'Gerçek tür: ${r.realTypeLabel}.',
                  style: txt(16, color: C.bone, height: 1.5),
                ),
            ],
          ),
        ),
        lower,
      ],
    );
  }

  Widget _archiveLink(BuildContext context) => AppCard(
    onTap: () => context.push('/arsiv'),
    child: Row(
      children: [
        const Icon(Icons.folder_zip_outlined),
        const SizedBox(width: 12),
        const Expanded(
          child: Text(
            S.seeArchive,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        const Icon(Icons.chevron_right_rounded),
      ],
    ),
  );

  Widget _cmpCell(
    String label,
    String big,
    String? sub,
    bool bad, {
    TextSpan? nameSpan,
  }) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: C.film2,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: bad ? C.scan : C.filmLine,
        width: bad ? 1.5 : 1,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          trUpper(label),
          style: mono(
            11,
            color: bad ? C.scan : C.boneDim,
            weight: FontWeight.w700,
          ).copyWith(letterSpacing: 0.9),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            big,
            style: txt(
              28,
              color: Colors.white,
              weight: FontWeight.w800,
              spacing: -0.5,
            ),
          ),
        ),
        const SizedBox(height: 2),
        if (nameSpan != null)
          Text.rich(
            TextSpan(
              style: txt(15, color: C.bone),
              children: [nameSpan],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        if (sub != null)
          Text(
            sub,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: txt(15, color: C.boneDim),
          ),
      ],
    ),
  );

  Widget _reasonRow(BuildContext context, ScanResult r, Finding f) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      onTap: () => showEvidence(context, r, f),
      child: Row(
        children: [
          Dot(f.severity == Severity.high ? C.red : C.scan),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.titleTr, style: txt(17, weight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(
                  firstSentence(f.reasonTr),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: txt(14.5, color: C.dim),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    ),
  );
}

// ---- findings --------------------------------------------------------------------------------

class FindingsScreen extends ConsumerWidget {
  const FindingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = _cur(ref);
    if (r == null) return const Scaffold(body: SizedBox.shrink());
    return Page(
      title: S.findings,
      children: [
        for (final f in r.sorted)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        f.severity == Severity.high
                            ? Icons.flag_outlined
                            : Icons.warning_amber_rounded,
                        color: f.severity == Severity.high ? C.red : C.amber,
                        size: 28,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            f.titleTr,
                            style: txt(
                              18,
                              weight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Pill(
                        sevLabel(f.severity),
                        tone: sevTone(f.severity),
                        icon: f.severity == Severity.high
                            ? Icons.flag_outlined
                            : Icons.warning_amber_rounded,
                        height: 32,
                      ),
                    ],
                  ),
                  const Gap(10),
                  Text(f.reasonTr, style: txt(15.5, height: 1.45)),
                  const Gap(12),
                  MonoBlock(children: [evidenceLine(f)]),
                  const Gap(12),
                  Btn(
                    S.openEvidence,
                    kind: BtnKind.ghost,
                    onTap: () => showEvidence(context, r, f),
                  ),
                ],
              ),
            ),
          ),
        if (r.sorted.isNotEmpty) ...[
          const SectionLabel(S.whatToDo),
          AppCard(
            child: Column(
              children: [
                for (var i = 0; i < S.todo.length; i++)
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
                                S.todo[i].$1,
                                style: txt(16, weight: FontWeight.w700),
                              ),
                              if (S.todo[i].$2 != null)
                                Text(
                                  S.todo[i].$2!,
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
        ],
        const InfoNote(S.notLookedRed),
        const Gap(14),
        Btn(
          S.seeFingerprint,
          kind: BtnKind.ghost,
          onTap: () => context.push('/parmak-izi'),
        ),
      ],
    );
  }
}

/// One compact line of evidence, in mono on dark: entry path, offset and bytes.
Widget evidenceLine(Finding f) {
  final e = f.evidence;
  final spans = <InlineSpan>[];
  if (e.entryPath != null) {
    spans.add(
      TextSpan(
        text: '${e.entryPath}  ',
        style: mono(13, color: C.bone),
      ),
    );
  }
  if (e.offset != null && e.bytesHex != null && _hexRe.hasMatch(e.bytesHex!)) {
    spans.add(
      TextSpan(
        text:
            '@ 0x${e.offset!.toRadixString(16).padLeft(4, '0').toUpperCase()}  ',
        style: mono(13, color: C.boneDim),
      ),
    );
    spans.add(hl(e.bytesHex!));
  } else {
    if (e.offset != null) {
      spans.add(
        TextSpan(
          text:
              '@ 0x${e.offset!.toRadixString(16).padLeft(4, '0').toUpperCase()}  ',
          style: mono(13, color: C.boneDim),
        ),
      );
    }
    if (e.bytesHex != null) spans.add(hl(e.bytesHex!));
  }
  if (spans.isEmpty) {
    spans.add(
      TextSpan(
        text: f.id,
        style: mono(13, color: C.bone),
      ),
    );
  }
  return SelectableText.rich(
    TextSpan(children: spans),
    style: mono(13, color: C.bone, height: 1.5),
  );
}

// ---- evidence sheet --------------------------------------------------------------------------

void showEvidence(BuildContext context, ScanResult r, Finding f) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: C.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (_) => _EvidenceSheet(r: r, f: f),
  );
}

String _falseAlarm(Finding f) {
  final id = f.id;
  if (id == 'type.mismatch') {
    return 'Çok seyrek. Ad ile içerik uyuşmadığında gerçekten dosya adı yanıltıcıdır; ama gönderen yanlışlıkla yanlış ad vermiş olabilir.';
  }
  if (id.startsWith('name.bidi')) {
    return 'Normal bir dosya adında yön kontrol karakteri neredeyse hiç bulunmaz. Arapça ve İbranice adlar yön karakteri kullanabilir; bu yüzden yalnız uzantıyı değiştirenleri işaretleriz.';
  }
  if (id == 'name.double_ext') {
    return '"yedek.tar.gz" gibi çift uzantılar normaldir. Yalnızca belge/resim uzantısının hemen ardından program uzantısı gelirse bayrak çekeriz.';
  }
  if (id == 'zip.slip') {
    return 'Seyrek. Bazı eski araçlar "../" içeren yollar yazabilir; yine de açan program buna izin vermemeli.';
  }
  if (id == 'zip.bomb') {
    return 'Sıfırlarla dolu disk görüntüleri gibi gerçek dosyalar da çok iyi sıkışır. Bu yüzden eşik aşıldığında kesin hüküm değil, uyarı veririz.';
  }
  if (id.startsWith('zip.')) {
    return 'Yazılım paketlerinde (kurulum arşivleri, APK/JAR) program olması normaldir. Bu kural yalnız belge/resim arşivi gibi görünenler için çalışır.';
  }
  if (id.startsWith('ooxml.template') || id.startsWith('ooxml.external')) {
    return 'Kurumların kendi iç şablon sunucuları olabilir; ama adres bilinmeyen bir siteyse bayrak haklıdır.';
  }
  if (id.startsWith('ooxml') || id.startsWith('ole2')) {
    return 'Evet. Şirket içi makrolu Excel dosyaları gibi meşru kullanımlar var; göndereni tanıyorsan ve beklemiyorsan şüphelen.';
  }
  if (id.startsWith('pdf')) {
    return 'Etkileşimli formlarda JavaScript olabilir. Baktığın belge basit bir bilgi sayfasıysa bu bulgu şüphelidir.';
  }
  if (id.startsWith('html') || id.startsWith('svg')) {
    return 'Bazı meşru web uygulamaları da Blob ile dosya kaydeder. Üçü birden (büyük base64 + Blob + indirme) görülünce bayrak çekeriz.';
  }
  if (id.startsWith('iso')) {
    return 'Evet, Linux kurulum dosyaları da ISO\'dur. Bu yüzden karar "Kırmızı bayrak" değil, "Dikkat".';
  }
  if (id.startsWith('apk')) {
    return 'Bazı meşru uygulamalar da bu izinleri ister; ama bu izinlerin bir araya gelmesi kötü amaçlı yazılımlarda sık görülür.';
  }
  return 'Olabilir. Bu bir antivirüs değildir; kural tabanlı bir ön bakıştır. Göndereni tanıyorsan ve dosyayı bekliyorsan ayrıca doğrula.';
}

class _EvidenceSheet extends StatelessWidget {
  const _EvidenceSheet({required this.r, required this.f});
  final ScanResult r;
  final Finding f;

  @override
  Widget build(BuildContext context) {
    final id = f.id;
    final head = _bytesOf(r.headHex ?? '');
    final e = f.evidence;
    final blocks = <Widget>[];
    String label(String s) => s;

    if (id == 'type.mismatch') {
      final exp = expectedHeader(r.claimedExt);
      final hiLen = _hexRe.hasMatch(e.bytesHex ?? '')
          ? _bytesOf(e.bytesHex!).length
          : 4;
      if (exp.isNotEmpty) {
        blocks.addAll([
          const SectionLabel(S.expected),
          MonoBlock(
            caption: 'Gerçek bir ${r.claimedExt.toUpperCase()} dosyasının başı',
            children: [
              hexRows(_bytesOf(exp), hi: _bytesOf(exp).length.clamp(0, 4)),
            ],
          ),
        ]);
      }
      blocks.addAll([
        const SectionLabel(S.found),
        MonoBlock(
          caption:
              '${plainName(r.displayName)}, ofset 0x${(e.offset ?? 0).toRadixString(16).padLeft(4, '0').toUpperCase()}',
          children: [
            head.isNotEmpty && (e.offset ?? 0) == 0
                ? hexRows(head, hi: hiLen)
                : evidenceLine(f),
          ],
        ),
      ]);
      if (r.entries.isNotEmpty) {
        final shown = r.entries.take(5).toList();
        blocks.addAll([
          const SectionLabel(S.inPackage),
          KeyValueCard([for (final en in shown) (en.name, S.present)]),
        ]);
      }
    } else if (id == 'name.double_ext') {
      final base = plainName(r.displayName);
      final parts = base.split('.');
      blocks.addAll([
        const SectionLabel('Adın parçaları'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  style: txt(22, weight: FontWeight.w700),
                  children: [
                    TextSpan(text: parts.take(parts.length - 2).join('.')),
                    TextSpan(
                      text:
                          '.${parts.length >= 2 ? parts[parts.length - 2] : ''}',
                      style: txt(22, color: C.amber, weight: FontWeight.w800),
                    ),
                    TextSpan(
                      text: '.${parts.last}',
                      style: txt(22, color: C.red, weight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              const Gap(8),
              Row(
                children: [
                  Pill('aldatmaca', tone: Tone.amber),
                  const SizedBox(width: 8),
                  Pill('gerçek tür: program', tone: Tone.red),
                ],
              ),
            ],
          ),
        ),
        if (head.isNotEmpty) ...[
          const SectionLabel(S.evidenceTitle),
          MonoBlock(
            caption: 'İçerik: ofset 0x0000',
            children: [hexRows(head, hi: 2)],
          ),
        ],
      ]);
    } else if (id == 'name.bidi' || id == 'name.zero_width') {
      blocks.addAll([
        const SectionLabel('Telefonda böyle görünür'),
        AppCard(
          child: Text(
            visualName(r.displayName),
            style: txt(20, weight: FontWeight.w700),
          ),
        ),
        const SectionLabel('Gerçekte'),
        MonoBlock(
          children: [
            Text.rich(
              TextSpan(children: _revealSpans(r.displayName)),
              style: mono(15, color: C.bone, height: 1.6),
            ),
          ],
        ),
        const SectionLabel('Kanıt: ad baytları (UTF-8)'),
        MonoBlock(
          caption: e.bytesHex == null ? null : 'Karakter ${e.bytesHex}',
          children: [
            hexRows(
              r.displayName.codeUnits
                      .take(24)
                      .map(
                        (c) => (c & 0xFF)
                            .toRadixString(16)
                            .padLeft(2, '0')
                            .toUpperCase(),
                      )
                      .toList()
                      .isEmpty
                  ? []
                  : _utf8Hex(r.displayName),
              hi: 0,
            ),
          ],
        ),
      ]);
    } else if (id == 'zip.slip') {
      final path = e.entryPath ?? '';
      blocks.addAll([
        const SectionLabel('Yol hesabı'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('açılacak klasör', style: txt(13, color: C.dim)),
              Text(
                '/Download/${plainName(r.displayName).replaceAll('.zip', '')}/',
                style: mono(13.5, weight: FontWeight.w700),
              ),
              const Gap(10),
              Text('giriş adı', style: txt(13, color: C.dim)),
              Text(
                path,
                style: mono(13.5, color: C.red, weight: FontWeight.w700),
              ),
              const Gap(10),
              Text('sonuç', style: txt(13, color: C.dim)),
              Text(
                _resolveOutside(path),
                style: mono(13.5, weight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SectionLabel('Biz ne yaptık?'),
        const AppCard(
          child: Text(
            'Arşivi çıkarmadık. Yalnızca merkezi dizini (adlar listesi) okuduk.',
            style: TextStyle(fontSize: 15.5, height: 1.4),
          ),
        ),
      ]);
    } else if (id == 'zip.bomb') {
      final ratio = r.zipRatio ?? 0;
      blocks.addAll([
        const SectionLabel('Oran'),
        KeyValueCard([
          ('Arşivin boyutu', fmtSize(r.size)),
          ('Açılınca toplam', fmtSize(r.zipTotal ?? 0)),
          ('Dosya sayısı', '${r.entries.length}'),
          ('Oran', '${ratio.toStringAsFixed(0)} kat'),
        ]),
        const InfoNote(
          'Eşik: 100 kat. Hiçbir şey açılmadı; boyutlar arşivin kendi listesinden okundu.',
        ),
      ]);
    } else if (id.startsWith('apk.')) {
      blocks.addAll([
        if (r.packageName != null) ...[
          const SectionLabel('Uygulama'),
          KeyValueCard([('Paket adı (iddia)', r.packageName!)]),
        ],
        if (r.permissions.isNotEmpty) ...[
          const SectionLabel('İstediği izinler'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final p in r.permissions.take(20))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(p, style: mono(13, weight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
        ],
        const SectionLabel(S.evidenceTitle),
        MonoBlock(children: [evidenceLine(f)]),
      ]);
    } else {
      blocks.addAll([
        const SectionLabel(S.evidenceTitle),
        MonoBlock(
          caption: e.entryPath != null
              ? 'Dosyanın içinde bulunan giriş'
              : 'Dosyadan okunan bayt',
          children: [evidenceLine(f)],
        ),
      ]);
      if (id == 'zip.double_ext' ||
          id == 'file.executable' ||
          id.startsWith('zip.')) {
        final en = r.entries.where((x) => x.name == e.entryPath).firstOrNull;
        if (en != null) {
          blocks.addAll([
            const Gap(10),
            KeyValueCard([
              ('Yol', en.name),
              ('Boyut', fmtSize(en.uncompressed)),
              ('Sıkıştırılmış', fmtSize(en.compressed)),
            ]),
          ]);
        }
      }
      if (id == 'iso.disk_image' && e.offset != null) {
        blocks.add(
          InfoNote(
            'ISO 9660 imzası "CD001" ofset 0x${e.offset!.toRadixString(16).toUpperCase()} adresinde bulundu.',
          ),
        );
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 5,
            decoration: BoxDecoration(
              color: const Color(0xFFCFCABC),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const Gap(14),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        trUpper(plainName(r.displayName)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mono(
                          12,
                          color: C.dim,
                          weight: FontWeight.w700,
                        ).copyWith(letterSpacing: 0.9),
                      ),
                    ),
                    Pill(
                      sevLabel(f.severity),
                      tone: sevTone(f.severity),
                      icon: f.severity == Severity.high
                          ? Icons.flag_outlined
                          : Icons.warning_amber_rounded,
                      height: 32,
                    ),
                  ],
                ),
                const Gap(10),
                Text(
                  label(f.titleTr),
                  style: txt(
                    26,
                    weight: FontWeight.w800,
                    height: 1.15,
                    spacing: -0.4,
                  ),
                ),
                const Gap(10),
                Text(f.reasonTr, style: txt(16.5, height: 1.45)),
                ...blocks,
                const SectionLabel(S.falseAlarm),
                Text(
                  _falseAlarm(f),
                  style: txt(15, color: C.dim, height: 1.45),
                ),
                const Gap(18),
              ],
            ),
          ),
          Btn(S.close, onTap: () => Navigator.of(context).pop()),
        ],
      ),
    );
  }
}

List<String> _utf8Hex(String s) => [
  for (final b in s.runes.expand(
    (c) =>
        String.fromCharCode(c).codeUnits.length == 1 && c < 128 ? [c] : _enc(c),
  ))
    b.toRadixString(16).padLeft(2, '0').toUpperCase(),
].take(40).toList();
List<int> _enc(int c) => String.fromCharCode(c).runes
    .expand(
      (_) =>
          Uri.encodeComponent(String.fromCharCode(c))
              .split('%')
              .where((x) => x.isNotEmpty)
              .map((x) => int.parse(x.substring(0, 2), radix: 16)),
    )
    .toList();

List<InlineSpan> _revealSpans(String name) {
  final revealed = revealName(name);
  final parts = revealed.split(RegExp(r'(?=\[)|(?<=\])'));
  return [
    for (final p in parts)
      if (p.startsWith('[') && p.endsWith(']'))
        hl(p.substring(1, p.length - 1), size: 13)
      else
        TextSpan(text: p),
  ];
}

String _resolveOutside(String path) {
  final segs = <String>[];
  for (final s in path.split('/')) {
    if (s == '..') {
      if (segs.isNotEmpty) segs.removeLast();
    } else if (s.isNotEmpty && s != '.') {
      segs.add(s);
    }
  }
  return '/${segs.join('/')}';
}

// ---- archive ---------------------------------------------------------------------------------

class ArchiveScreen extends ConsumerStatefulWidget {
  const ArchiveScreen({super.key});
  @override
  ConsumerState<ArchiveScreen> createState() => _ArchiveState();
}

class _ArchiveState extends ConsumerState<ArchiveScreen> {
  bool _onlyFlagged = true;
  @override
  Widget build(BuildContext context) {
    final r = _cur(ref);
    if (r == null) return const Scaffold(body: SizedBox.shrink());
    final flagged = r.entries.where((e) => e.flagReason != null).length;
    final list = _onlyFlagged && flagged > 0
        ? r.entries.where((e) => e.flagReason != null).toList()
        : r.entries;
    return Page(
      title: S.archive,
      children: [
        Text(plainName(r.displayName), style: txt(22, weight: FontWeight.w800)),
        const Gap(6),
        Row(
          children: [
            Expanded(
              child: Text(
                '${r.realTypeLabel.split(' (').first} · ${fmtSize(r.size)} · ${r.entries.length} giriş',
                style: txt(15, color: C.dim),
              ),
            ),
            if (flagged > 0) Pill('$flagged işaretli', tone: Tone.red),
          ],
        ),
        const Gap(10),
        Text(S.archiveNote, style: txt(14.5, color: C.dim)),
        const Gap(14),
        Row(
          children: [
            _chip(
              '${S.flagged} ($flagged)',
              _onlyFlagged,
              () => setState(() => _onlyFlagged = true),
            ),
            const SizedBox(width: 8),
            _chip(
              '${S.allEntries} (${r.entries.length})',
              !_onlyFlagged,
              () => setState(() => _onlyFlagged = false),
            ),
          ],
        ),
        const Gap(14),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            children: [
              for (var i = 0; i < list.length; i++)
                InkWell(
                  onTap: list[i].flagReason == null
                      ? null
                      : () {
                          final f = r.findings
                              .where(
                                (x) => x.evidence.entryPath == list[i].name,
                              )
                              .firstOrNull;
                          if (f != null) showEvidence(context, r, f);
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      border: i < list.length - 1
                          ? const Border(bottom: BorderSide(color: C.line))
                          : null,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Dot(
                            list[i].flagReason != null ? C.red : C.line,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                list[i].name,
                                style: mono(14, weight: FontWeight.w700),
                              ),
                              const SizedBox(height: 3),
                              Text.rich(
                                TextSpan(
                                  style: txt(13.5, color: C.dim),
                                  children: [
                                    TextSpan(
                                      text: fmtSize(list[i].uncompressed),
                                    ),
                                    if (list[i].flagReason != null)
                                      TextSpan(
                                        text:
                                            ' · ${list[i].flagReason!.toLowerCase()}',
                                        style: txt(
                                          13.5,
                                          color: C.red,
                                          weight: FontWeight.w700,
                                        ),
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
                ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('Giriş yok.'),
                ),
            ],
          ),
        ),
        const Gap(14),
        KeyValueCard([
          (
            'Sıkıştırma oranı',
            '${(r.zipRatio ?? 0).toStringAsFixed(1).replaceAll('.', ',')} kat',
          ),
          ('Giriş sayısı', '${r.entries.length}'),
        ]),
      ],
    );
  }

  Widget _chip(String t, bool on, VoidCallback tap) => InkWell(
    onTap: tap,
    child: Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? C.film : C.soft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        t,
        style: txt(13.5, color: on ? C.bone : C.ink, weight: FontWeight.w700),
      ),
    ),
  );
}

// ---- fingerprint & VirusTotal ----------------------------------------------------------------

class FingerprintScreen extends ConsumerWidget {
  const FingerprintScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = _cur(ref);
    if (r == null) return const Scaffold(body: SizedBox.shrink());
    Widget hashCard(String name, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Lab(name)),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: v));
                    ScaffoldMessenger.of(context)
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('$name ${S.copied.toLowerCase()}'),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                  },
                  child: Row(
                    children: [
                      const Icon(Icons.copy_rounded, size: 17, color: C.calm),
                      const SizedBox(width: 4),
                      Text(
                        S.copy,
                        style: txt(14, color: C.calm, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Gap(8),
            SelectableText(v, style: mono(13.5, height: 1.45)),
          ],
        ),
      ),
    );
    return Page(
      title: S.fingerprint,
      children: [
        Text(plainName(r.displayName), style: txt(22, weight: FontWeight.w800)),
        Text(
          '${fmtSize(r.size)} · ${r.size} bayt',
          style: txt(15, color: C.dim),
        ),
        const Gap(10),
        Text(S.fpBody, style: txt(15, color: C.dim, height: 1.45)),
        const Gap(16),
        hashCard('SHA-256', r.sha256),
        hashCard('SHA-1', r.sha1),
        hashCard('MD5', r.md5),
        const Gap(4),
        Btn(
          S.openVt,
          kind: BtnKind.accent,
          icon: Icons.open_in_new_rounded,
          onTap: () => _openVt(context, r),
        ),
        const Gap(10),
        Text.rich(
          TextSpan(
            style: txt(14, color: C.dim, height: 1.45),
            children: const [TextSpan(text: S.vtNote)],
          ),
        ),
        const Gap(16),
        AppCard(
          onTap: () => context.push('/vt-key'),
          child: Row(
            children: [
              const Icon(Icons.key_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(S.ownKey, style: txt(15.5, weight: FontWeight.w700)),
                    Text(S.ownKeySub, style: txt(13.5, color: C.dim)),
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

/// User-started, hash-only lookup: only the SHA-256 goes into the address; the file is never sent.
Future<void> _openVt(BuildContext context, ScanResult r) async {
  final url = Uri.parse('https://www.virustotal.com/gui/file/${r.sha256}');
  var online = true;
  try {
    final res = await InternetAddress.lookup('www.virustotal.com')
        .timeout(const Duration(seconds: 3));
    online = res.isNotEmpty;
  } catch (_) {
    online = false;
  }
  if (!context.mounted) return;
  if (!online) {
    context.push('/vt-cevrimdisi');
    return;
  }
  final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) context.push('/vt-cevrimdisi');
}

class VtOfflineScreen extends ConsumerWidget {
  const VtOfflineScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = _cur(ref);
    final addr = r == null
        ? 'virustotal.com/gui/file/…'
        : 'virustotal.com/gui/file/${r.sha256.substring(0, 24)}...';
    return Page(
      title: S.fingerprint,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Btn(S.retry, onTap: r == null ? null : () => _openVt(context, r)),
          const Gap(10),
          Btn(S.backToResult, kind: BtnKind.ghost, onTap: () => context.pop()),
        ],
      ),
      children: [
        const Gap(40),
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(
              color: C.calmBg,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.wifi_off_rounded, size: 40, color: C.calm),
          ),
        ),
        const Gap(22),
        Text(
          S.vtOfflineTitle,
          textAlign: TextAlign.center,
          style: txt(24, weight: FontWeight.w800),
        ),
        const Gap(10),
        Text(
          S.vtOfflineBody,
          textAlign: TextAlign.center,
          style: txt(16, color: C.dim, height: 1.45),
        ),
        const Gap(22),
        const Lab(S.vtAddress),
        const Gap(8),
        MonoBlock(
          children: [Text(addr, style: mono(13, color: C.bone))],
        ),
      ],
    );
  }
}

class VtKeyScreen extends StatelessWidget {
  const VtKeyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    void note() => ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('Bu demoda anahtar saklanmaz.'),
          duration: Duration(seconds: 2),
        ),
      );
    return Page(
      title: S.vtKeyTitle,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Btn(S.save, onTap: note),
          const Gap(10),
          Btn(S.deleteKey, kind: BtnKind.ghost, onTap: note),
        ],
      ),
      children: [
        Text(S.vtKeyBody, style: txt(16, height: 1.45)),
        const Gap(18),
        const Lab(S.apiKey),
        const Gap(8),
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: C.line),
          ),
          child: Text(
            '••••••••••••••••••••••••',
            style: mono(16, color: C.dim),
          ),
        ),
        const InfoNote(S.vtKeyNote),
        const SectionLabel(S.quotaTitle),
        AppCard(
          color: C.amberBg,
          border: const Color(0xFFEBD9A4),
          child: Text(S.quotaBody, style: txt(15, height: 1.45)),
        ),
      ],
    );
  }
}
