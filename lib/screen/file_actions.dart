// Ways a file reaches the app: picker, bundled sample, Android share / open-with.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'scan_controller.dart';

/// Opens the system file picker and scans the chosen file.
Future<void> pickFile(WidgetRef ref) async {
  try {
    final f = await FilePicker.pickFile();
    if (f == null || f.path == null) return;
    await ref.read(scanProvider.notifier).start(f.path!, f.name);
  } catch (_) {
    // Picker failed or was closed: stay where we are.
  }
}

/// One demo sample: file in assets/demo-samples and the name shown on screen.
class Sample {
  const Sample(this.file, this.title, this.sub, {this.shown});
  final String file, title, sub;
  final String? shown;
}

const samples = <Sample>[
  Sample(
    'kargo-bilgisi.pdf',
    'kargo-bilgisi.pdf',
    'PDF açılış komutu + JavaScript',
  ),
  Sample('fatura.pdf.exe', 'fatura.pdf.exe', 'Çift uzantı'),
  Sample(
    'rtlo-sample.bin',
    'March 25 \u202Ecod.scr',
    'Ters yazı (RTLO) hilesi',
    shown: 'March 25 \u202Excod.scr',
  ),
  Sample('fotolar-zipslip.zip', 'fotolar.zip', 'Dışarı taşan yol adları'),
  Sample('bomba-demo.zip', 'yuk.zip', 'Sıkıştırma bombası'),
  Sample('faturalar.zip', 'faturalar.zip', 'Arşivin içinde program'),
  Sample('fatura.docm', 'fatura.docm', 'Makro + dış şablon'),
  Sample('ole-makro.doc', 'ole-makro.doc', 'Eski Office makrosu'),
  Sample('rapor.pdf', 'rapor.pdf', 'Adı PDF, içi Windows programı'),
  Sample('kargo.pdf', 'kargo.pdf', 'Adı PDF, içi Android uygulaması'),
  Sample('smuggle.html', 'indir.html', 'HTML kaçakçılığı'),
  Sample(
    'padded-name.bin',
    'belge   …   .exe',
    'Boşlukla uzatılmış ad',
    shown: 'belge                              .exe',
  ),
  Sample('logo.svg', 'logo.svg', 'Betik içeren SVG'),
  Sample('selfi.jpg', 'selfi.jpg', 'Uzantı ile içerik farklı'),
  Sample('merhaba.txt', 'merhaba.txt', 'Düz metin'),
  Sample('tatil.png', 'tatil.png', 'Gerçek PNG'),
  Sample('temiz-belge.docx', 'temiz-belge.docx', 'Makrosuz Word belgesi'),
  Sample('temiz-rapor.pdf', 'temiz-rapor.pdf', 'Sade PDF'),
  Sample('temiz.zip', 'temiz.zip', 'Sade arşiv'),
];

/// Copies a bundled sample to a temp file and scans it.
Future<void> scanSample(WidgetRef ref, Sample s) async {
  final data = await rootBundle.load('assets/demo-samples/${s.file}');
  final dir = await getTemporaryDirectory();
  final out = File('${dir.path}/${s.file}');
  await out.writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    flush: true,
  );
  await ref.read(scanProvider.notifier).start(out.path, s.shown ?? s.file);
}

/// Android only: a file shared to the app (share menu or "open with") starts a scan.
/// Returns a cleanup function that stops listening.
void Function() listenForSharedFiles(WidgetRef ref) {
  if (!Platform.isAndroid) return () {};
  void onShared(List<SharedMediaFile> files) {
    if (files.isEmpty) return;
    final path = files.first.path;
    ReceiveSharingIntent.instance.reset();
    ref.read(scanProvider.notifier).start(path, path.split('/').last);
  }

  ReceiveSharingIntent.instance.getInitialMedia().then(onShared);
  final sub = ReceiveSharingIntent.instance.getMediaStream().listen(onShared);
  return sub.cancel;
}
