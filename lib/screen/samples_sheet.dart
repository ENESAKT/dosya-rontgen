// Bottom sheet with the demo samples.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui.dart';
import 'file_actions.dart';

void showSamplesSheet(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: C.paper,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.of(context).size.height * 0.75,
    ),
    builder: (sheet) => ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text('Örnek dosyalar', style: txt(18, weight: FontWeight.w700)),
        const Gap(4),
        Text(
          'Hepsi zararsız, deneme için hazırlandı.',
          style: txt(13, color: C.dim),
        ),
        const Gap(12),
        for (final s in samples)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onTap: () {
                Navigator.of(sheet).pop();
                scanSample(ref, s);
              },
              child: Row(
                children: [
                  const Icon(Icons.description_outlined, color: C.dim),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(13, weight: FontWeight.w600),
                        ),
                        Text(s.sub, style: txt(12, color: C.dim)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
