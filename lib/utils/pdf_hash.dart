import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

class PdfHash {
  static Future<String> generateFileHash(File file) async {
    try {
      if (!await file.exists()) {
        return _generateStringHash(file.path);
      }

      final size = await file.length();

      if (size < 50 * 1024 * 1024) {
        final digest = await sha256.bind(file.openRead()).first;
        return digest.toString();
      } else {
        final stat = await file.stat();
        final data =
            '${file.path}_${stat.size}_${stat.modified.millisecondsSinceEpoch}';
        return sha256.convert(utf8.encode(data)).toString();
      }
    } catch (e) {
      return _generateStringHash(
          '${file.path}_${DateTime.now().millisecondsSinceEpoch}');
    }
  }

  static String _generateStringHash(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }

  static String generateStringHash(String input) {
    return _generateStringHash(input);
  }
}
