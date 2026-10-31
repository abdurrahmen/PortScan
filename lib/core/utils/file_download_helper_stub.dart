import 'dart:typed_data';

Future<void> platformDownloadPdf({
  required Uint8List bytes,
  required String filename,
}) async {
  throw UnsupportedError('Platform not supported');
}
