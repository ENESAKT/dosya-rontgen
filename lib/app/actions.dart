import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import 'scan_service.dart';

/// Starts a scan and shows the progress screen.
void beginScan(
  BuildContext context,
  WidgetRef ref, {
  required String path,
  required String name,
  required String origin,
}) {
  ref.read(currentResultProvider.notifier).set(null);
  ref
      .read(scanProvider.notifier)
      .start(path: path, displayName: name, origin: origin);
  context.push('/tarama');
}

Future<void> pickAndScan(BuildContext context, WidgetRef ref) async {
  PlatformFile? f;
  try {
    f = await FilePicker.pickFile();
  } catch (_) {
    if (context.mounted) context.push('/hata/okunamadi');
    return;
  }
  if (f == null || f.path == null || !context.mounted) return;
  beginScan(
    context,
    ref,
    path: f.path!,
    name: f.name,
    origin: 'Dosya seçiciden',
  );
}

class Sample {
  const Sample(
    this.file,
    this.title,
    this.sub,
    this.tag,
    this.expect, {
    this.displayName,
  });
  final String file, title, sub, tag, expect;
  final String? displayName;
  String get shown => displayName ?? file;
}

/// Harmless generated samples bundled under assets/demo-samples (see samples/make_samples.py).
const samples = <Sample>[
  Sample(
    'kargo-bilgisi.pdf',
    'kargo-bilgisi.pdf',
    'PDF açılış komutu + JavaScript',
    'OpenAction',
    'kirmizi',
  ),
  Sample(
    'fatura.pdf.exe',
    'fatura.pdf.exe',
    'Çift uzantı',
    'Çift uzantı',
    'kirmizi',
  ),
  Sample(
    'rtlo-sample.bin',
    'March 25 \u202Ecod.scr',
    'Ters yazı (RTLO) hilesi',
    'Gizli yön karakteri',
    'kirmizi',
    displayName: 'March 25 \u202Excod.scr',
  ),
  Sample(
    'fotolar-zipslip.zip',
    'fotolar.zip',
    'Dışarı taşan yol adları',
    'Zip Slip',
    'kirmizi',
  ),
  Sample(
    'bomba-demo.zip',
    'yuk.zip',
    'Sıkıştırma bombası',
    'Yüksek oran',
    'kirmizi',
  ),
  Sample(
    'faturalar.zip',
    'faturalar.zip',
    'Arşivin içinde program',
    'Program var',
    'kirmizi',
  ),
  Sample(
    'fatura.docm',
    'fatura.docm',
    'Makro + dış şablon',
    'Makro, şablon',
    'kirmizi',
  ),
  Sample(
    'ole-makro.doc',
    'ole-makro.doc',
    'Eski Office makrosu',
    'Makro',
    'kirmizi',
  ),
  Sample(
    'rapor.pdf',
    'rapor.pdf',
    'Adı PDF, içi Windows programı',
    'Ad ile içerik uyuşmuyor',
    'kirmizi',
  ),
  Sample(
    'kargo.pdf',
    'kargo.pdf',
    'Adı PDF, içi Android uygulaması',
    'APK',
    'kirmizi',
  ),
  Sample(
    'smuggle.html',
    'indir.html',
    'HTML kaçakçılığı',
    'Blob + base64',
    'kirmizi',
  ),
  Sample('kurulum.iso', 'kurulum.iso', 'Disk görüntüsü', 'Dikkat', 'dikkat'),
  Sample(
    'padded-name.bin',
    'belge   …   .exe',
    'Boşlukla uzatılmış ad',
    'Ad boşlukla uzatılmış',
    'dikkat',
    displayName: 'belge                              .exe',
  ),
  Sample('sifreli.zip', 'sifreli.zip', 'Şifreli arşiv', 'Şifreli', 'dikkat'),
  Sample('ekler.zip', 'ekler.zip', 'Arşiv bulgusu', 'Dikkat', 'dikkat'),
  Sample('logo.svg', 'logo.svg', 'Betik içeren SVG', 'SVG betiği', 'dikkat'),
  Sample(
    'selfi.jpg',
    'selfi.jpg',
    'Uzantı ile içerik farklı',
    'Ad ile içerik',
    'dikkat',
  ),
  Sample('merhaba.txt', 'merhaba.txt', 'Düz metin', 'Bulgu yok', 'bulunamadi'),
  Sample('tatil.png', 'tatil.png', 'Gerçek PNG', 'Bulgu yok', 'bulunamadi'),
  Sample(
    'temiz-belge.docx',
    'temiz-belge.docx',
    'Makrosuz Word belgesi',
    'Bulgu yok',
    'bulunamadi',
  ),
  Sample(
    'temiz-rapor.pdf',
    'temiz-rapor.pdf',
    'Sade PDF',
    'Bulgu yok',
    'bulunamadi',
  ),
  Sample('temiz.zip', 'temiz.zip', 'Sade arşiv', 'Bulgu yok', 'bulunamadi'),
];

Future<void> scanSample(BuildContext context, WidgetRef ref, Sample s) async {
  final data = await rootBundle.load('assets/demo-samples/${s.file}');
  final dir = await getTemporaryDirectory();
  final out = File('${dir.path}/${s.file}');
  await out.writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    flush: true,
  );
  if (!context.mounted) return;
  beginScan(context, ref, path: out.path, name: s.shown, origin: 'Örnek dosya');
}

class SharedFile extends Notifier<(String, String)?> {
  @override
  (String, String)? build() => null;
  void set((String, String)? v) => state = v;
}

final currentSharedProvider = NotifierProvider<SharedFile, (String, String)?>(
  SharedFile.new,
);

void beginScanFromShare(
  BuildContext context,
  WidgetRef ref,
  String path,
  String name,
) => beginScan(
  context,
  ref,
  path: path,
  name: name,
  origin: 'Paylaş menüsünden',
);
