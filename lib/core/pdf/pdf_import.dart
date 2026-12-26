import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class PickedPdf {
  const PickedPdf({required this.name, required this.path, this.bytes});

  final String name;
  final String path;
  final Uint8List? bytes;
}

Future<PickedPdf?> pickPdfFile() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['pdf'],
  );
  if (file == null) return null;

  final path = file.path;
  if (path != null && path.isNotEmpty) {
    return PickedPdf(name: file.name, path: path);
  }

  final bytes = await file.readAsBytes();
  final tempDir = Directory.systemTemp;
  final tempPath =
      '${tempDir.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}.pdf';
  await File(tempPath).writeAsBytes(bytes, flush: true);
  return PickedPdf(name: file.name, path: tempPath, bytes: bytes);
}
