import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import 'file_download_helper_stub.dart'
    if (dart.library.html) 'file_download_helper_web.dart'
    if (dart.library.io) 'file_download_helper_io.dart';

abstract final class FileDownloadHelper {
  /// Downloads a PDF file to the device / browser downloads.
  static Future<void> downloadPdf({
    required Uint8List bytes,
    required String filename,
  }) async {
    await platformDownloadPdf(bytes: bytes, filename: filename);
  }

  /// Shares a PDF file using the platform share sheet without path_provider.
  /// Falls back to downloading if sharing is unsupported (e.g. on web desktop).
  static Future<void> sharePdf({
    required Uint8List bytes,
    required String filename,
    String? subject,
    String? text,
  }) async {
    try {
      final xFile = XFile.fromData(
        bytes,
        name: filename,
        mimeType: 'application/pdf',
      );
      // ignore: deprecated_member_use
      final result = await Share.shareXFiles(
        [xFile],
        subject: subject,
        text: text,
      );
      if (kIsWeb && result.status == ShareResultStatus.unavailable) {
        await downloadPdf(bytes: bytes, filename: filename);
      }
    } catch (_) {
      // Fallback on web or platforms where native share fails
      await downloadPdf(bytes: bytes, filename: filename);
    }
  }
}
