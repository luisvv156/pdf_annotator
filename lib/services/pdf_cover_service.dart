import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:syncfusion_pdfviewer_platform_interface/pdfviewer_platform_interface.dart';

class PdfCoverService {
  /// Renderiza una miniatura de la PRIMERA página del PDF.
  ///
  /// Nota: esta función lee el PDF completo en memoria porque la plataforma
  /// (Syncfusion) inicializa el renderer con `documentBytes`.
  Future<Uint8List?> renderFirstPageThumbnail(
    String pdfPath, {
    int targetWidth = 160,
    int targetMaxHeight = 220,
  }) async {
    final file = File(pdfPath);
    if (!await file.exists()) return null;

    final bytes = await file.readAsBytes();
    final documentID =
        'cover_${DateTime.now().microsecondsSinceEpoch}_${pdfPath.hashCode}';

    try {
      await PdfViewerPlatform.instance.initializePdfRenderer(bytes, documentID);

      // Ajustar tamaño respetando proporción.
      final widths = await PdfViewerPlatform.instance.getPagesWidth(documentID);
      final heights =
          await PdfViewerPlatform.instance.getPagesHeight(documentID);

      final origW = widths != null && widths.isNotEmpty && widths.first is num
          ? (widths.first as num).toDouble()
          : 1.0;
      final origH =
          heights != null && heights.isNotEmpty && heights.first is num
              ? (heights.first as num).toDouble()
              : 1.0;

      final ratio = origH / origW;

      double outW = targetWidth.toDouble();
      double outH = outW * ratio;
      if (outH > targetMaxHeight) {
        final scale = targetMaxHeight / outH;
        outW = outW * scale;
        outH = targetMaxHeight.toDouble();
      }

      final rendered = await PdfViewerPlatform.instance.getPage(
        1,
        outW.round(),
        outH.round(),
        documentID,
      );

      if (rendered == null || rendered.isEmpty) return null;
      return _normalizeImageBytes(rendered, outW.round(), outH.round());
    } catch (e) {
      debugPrint('Error generando portada para $pdfPath: $e');
      return null;
    } finally {
      try {
        await PdfViewerPlatform.instance.closeDocument(documentID);
      } catch (_) {
        // Ignorar cierre si la plataforma no lo soporta o falla.
      }
    }
  }

  Future<Uint8List?> _normalizeImageBytes(
      Uint8List bytes, int width, int height) async {
    if (_isEncodedImage(bytes)) return bytes;

    final expectedRgbaBytes = width * height * 4;
    if (bytes.lengthInBytes < expectedRgbaBytes) {
      return null;
    }

    return _encodeRgbaToPng(
      bytes.sublist(0, expectedRgbaBytes),
      width: width,
      height: height,
    );
  }

  bool _isEncodedImage(Uint8List bytes) {
    if (bytes.length < 4) return false;

    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }

    // JPEG: FF D8
    if (bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return true;
    }

    // WEBP: "RIFF....WEBP"
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }

    return false;
  }

  Future<Uint8List?> _encodeRgbaToPng(
    Uint8List rgbaBytes, {
    required int width,
    required int height,
  }) async {
    try {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        rgbaBytes,
        width,
        height,
        ui.PixelFormat.rgba8888,
        completer.complete,
      );

      final image = await completer.future;
      final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return pngData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('Error convirtiendo portada RGBA->PNG: $e');
      return null;
    }
  }
}
