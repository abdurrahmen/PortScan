import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class PhotoDownloadUtils {
  static String getFilename({
    required String vin,
    required String type,
    required String? categoryName,
    required int index,
    required String url,
  }) {
    String ext = 'jpg';
    if (url.startsWith('data:image/')) {
      final endSlash = url.indexOf(';');
      if (endSlash > 11) {
        ext = url.substring(11, endSlash);
      }
    } else {
      final uri = Uri.tryParse(url);
      if (uri != null) {
        final path = uri.path;
        final dot = path.lastIndexOf('.');
        if (dot != -1) {
          ext = path.substring(dot + 1);
        }
      }
    }
    if (ext.length > 4) ext = 'jpg';

    final cleanCategory = categoryName != null
        ? categoryName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')
        : '';
    final typePart = type.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final suffix = cleanCategory.isNotEmpty ? '${typePart}_$cleanCategory' : typePart;

    return '${vin}_${suffix}_$index.$ext';
  }

  static Future<void> downloadAndShareZip({
    required String vin,
    required String type,
    required String? categoryName,
    required List<String> photoUrls,
  }) async {
    final zipEncoder = ZipEncoder();
    final archive = Archive();

    for (int i = 0; i < photoUrls.length; i++) {
      final url = photoUrls[i];
      Uint8List bytes;

      try {
        if (url.startsWith('data:image')) {
          final comma = url.indexOf(',');
          final b64 = comma >= 0 ? url.substring(comma + 1) : url;
          bytes = base64Decode(b64);
        } else {
          final response = await http.get(Uri.parse(url));
          if (response.statusCode == 200) {
            bytes = response.bodyBytes;
          } else {
            continue;
          }
        }

        final filename = getFilename(
          vin: vin,
          type: type,
          categoryName: categoryName,
          index: i,
          url: url,
        );

        archive.addFile(ArchiveFile(filename, bytes.length, bytes));
      } catch (_) {
        // Skip on error
      }
    }

    if (archive.isEmpty) {
      throw Exception('Aucune photo n\'a pu être téléchargée.');
    }

    final zipBytes = zipEncoder.encode(archive);
    if (zipBytes == null) {
      throw Exception('Erreur d\'encodage du fichier ZIP');
    }

    final tempDir = await getTemporaryDirectory();
    final cleanVin = vin.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final zipFile = File('${tempDir.path}/photos_$cleanVin.zip');
    await zipFile.writeAsBytes(zipBytes);

    await Share.shareXFiles(
      [XFile(zipFile.path, mimeType: 'application/zip')],
      subject: 'Photos Inspection $vin',
    );
  }
}
