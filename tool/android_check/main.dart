// App descartável do `tool/android_check.sh`: desenha os PDFs dos testes com o
// `Printing.raster`, que é o que o `PdfPreview` dos apps usa (no Android, o
// PdfRenderer do sistema), e grava cada página em PNG.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  try {
    final out = Directory('${(await getExternalStorageDirectory())!.path}/png')..createSync(recursive: true);
    final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
    final pdfs = assets.listAssets().where((a) => a.startsWith('pdfs/')).toList();
    var pages = 0;
    final watch = Stopwatch()..start();
    for (final asset in pdfs) {
      final bytes = (await rootBundle.load(asset)).buffer.asUint8List();
      final name = asset.substring('pdfs/'.length, asset.length - '.pdf'.length);
      var page = 0;
      // 216 dpi: a mesma resolução da referência (3 pixels por ponto).
      await for (final raster in Printing.raster(bytes, dpi: 216)) {
        page++;
        pages++;
        File('${out.path}/$name.$page.png').writeAsBytesSync(await raster.toPng());
      }
      if (page == 0) print('ANDROID_FALHOU: $name sem nenhuma página');
    }
    print('ANDROID_FIM: ${pdfs.length} PDFs, $pages páginas em ${watch.elapsedMilliseconds} ms');
  } on Object catch (e, stack) {
    print('ANDROID_FALHOU: $e\n$stack');
    print('ANDROID_FIM: com erro');
  }
}
