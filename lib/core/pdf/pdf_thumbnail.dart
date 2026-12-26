import 'dart:io';
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';

Future<bool> writePdfThumbnail({
  required String pdfPath,
  required String pngPath,
  int width = 240,
}) async {
  PdfDocument? document;
  PdfImage? rendered;
  ui.Image? image;
  try {
    document = await PdfDocument.openFile(pdfPath);
    if (document.pages.isEmpty) return false;
    final page = document.pages.first;
    final height = (width * page.height / page.width).round().clamp(1, 480);
    rendered = await page.render(
      width: width,
      height: height,
      fullWidth: width.toDouble(),
      fullHeight: height.toDouble(),
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) return false;
    image = await rendered.createImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return false;
    await File(pngPath).writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    return true;
  } catch (_) {
    return false;
  } finally {
    image?.dispose();
    rendered?.dispose();
    await document?.dispose();
  }
}
