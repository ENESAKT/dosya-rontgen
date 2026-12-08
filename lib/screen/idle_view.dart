// Start view: what the app does, "Dosya seç" and the sample entry.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui.dart';
import '../checks/all_checks.dart';
import '../checks/check.dart';
import 'file_actions.dart';
import 'palette.dart';
import 'samples_sheet.dart';

class IdleView extends ConsumerWidget {
  const IdleView({super.key});

  static const _groups = [
    (CheckGroup.nameTricks, 'Ad hileleri', 'Çift uzantı, gizli karakter'),
    (CheckGroup.packageType, 'Paket türü', 'Arşiv ve uygulama paketi'),
    (CheckGroup.documentContent, 'Belge içeriği', 'Makro, bağlantı, PDF, HTML'),
    (CheckGroup.fingerprint, 'Parmak izi', 'Dosyanın kimliği'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                decoration: BoxDecoration(
                  color: C.film,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 56,
                      height: 70,
                      decoration: BoxDecoration(
                        color: C.film2,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: C.filmLine, width: 1.5),
                      ),
                      child: const Icon(
                        Icons.description_outlined,
                        color: C.bone,
                      ),
                    ),
                    const Gap(16),
                    Text(
                      'Açmadan önce, dosyanın içine bak.',
                      style: txt(
                        23,
                        color: Colors.white,
                        weight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const Gap(8),
                    Text(
                      '12 kontrol sırayla çalışır. Takılan her kontrol, ne bulduğunu ve nedenini düz Türkçeyle yazar.',
                      style: txt(13.5, color: C.boneDim, height: 1.45),
                    ),
                  ],
                ),
              ),
              const Gap(16),
              for (final g in _groups)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _GroupCard(g.$1, g.$2, g.$3),
                ),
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
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: C.scan,
                    foregroundColor: const Color(0xFF1B1304),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => pickFile(ref),
                  child: Text(
                    'Dosya seç',
                    style: txt(
                      16,
                      weight: FontWeight.w700,
                      color: const Color(0xFF1B1304),
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => showSamplesSheet(context, ref),
                child: Text(
                  'Örnek dosyayla dene',
                  style: txt(14, color: C.calm, weight: FontWeight.w600),
                ),
              ),
              Text(
                'Dosya telefonundan çıkmaz. Antivirüs değildir.',
                textAlign: TextAlign.center,
                style: txt(11.5, color: C.dim),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard(this.group, this.title, this.sub);
  final CheckGroup group;
  final String title, sub;

  @override
  Widget build(BuildContext context) {
    final c = groupColor(group);
    // Count comes from the real list of checks, so it can never be wrong.
    final count = '${allChecks.where((k) => k.group == group).length} kontrol';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.line),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(groupIcon(group), color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: txt(14, weight: FontWeight.w700)),
                Text(sub, style: txt(12, color: C.dim)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Color.alphaBlend(c.withValues(alpha: 0.12), Colors.white),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              count,
              style: mono(11, color: c, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
