import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/libro.dart';
import '../database/database_helper.dart';
import 'pdf_cover_service.dart';
import '../utils/pdf_hash.dart';
import '../utils/constants.dart';

enum ScanProcessStatus { added, existing, failed }

class ScanProgress {
  final int scannedFiles;
  final int foundPdfs;
  final int added;
  final int existing;
  final int failed;
  final String? currentPath;

  const ScanProgress({
    required this.scannedFiles,
    required this.foundPdfs,
    required this.added,
    required this.existing,
    required this.failed,
    this.currentPath,
  });
}

class ScanResult {
  final int scannedFiles;
  final int foundPdfs;
  final int added;
  final int existing;
  final int failed;
  final int removedMissing;

  const ScanResult({
    required this.scannedFiles,
    required this.foundPdfs,
    required this.added,
    required this.existing,
    required this.failed,
    required this.removedMissing,
  });
}

class ProcessPdfResult {
  final ScanProcessStatus status;
  final Libro? libro;

  const ProcessPdfResult({
    required this.status,
    this.libro,
  });
}

class PdfScannerService {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final PdfCoverService _coverService = PdfCoverService();
  static const int _progressStep = 10;
  static const int _textPreviewLength = 800;

  Future<bool> solicitarPermisos() async {
    if (!Platform.isAndroid) return true;

    var status = await Permission.storage.status;
    if (!status.isGranted) {
      status = await Permission.storage.request();
    }
    return status.isGranted;
  }

  Stream<File> _streamPdfFiles(String path) async* {
    final directory = Directory(path);
    if (!await directory.exists()) return;

    try {
      await for (final entity
          in directory.list(recursive: true, followLinks: false)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.pdf')) {
          yield entity;
        }
      }
    } catch (e) {
      debugPrint('Error escaneando directorio $path: $e');
    }
  }

  Map<String, dynamic> _buildScanMetadata(FileStat stat) {
    return {
      'scan_size': stat.size,
      'scan_modified_ms': stat.modified.millisecondsSinceEpoch,
    };
  }

  bool _isUnchangedByMetadata(Libro libro, FileStat stat) {
    final metadata = libro.metadata;
    if (metadata == null) return false;
    final storedSize = metadata['scan_size'];
    final storedModified = metadata['scan_modified_ms'];
    return storedSize is int &&
        storedModified is int &&
        storedSize == stat.size &&
        storedModified == stat.modified.millisecondsSinceEpoch;
  }

  bool _isTextIndexCurrent(
    Libro libro,
    FileStat stat,
    Map<String, dynamic>? aiDocument,
  ) {
    if (aiDocument == null) return false;
    final sourceSize = aiDocument['source_size'];
    final sourceModifiedMs = aiDocument['source_modified_ms'];
    return sourceSize is int &&
        sourceModifiedMs is int &&
        sourceSize == stat.size &&
        sourceModifiedMs == stat.modified.millisecondsSinceEpoch;
  }

  Future<void> _indexPdfText(
    File file,
    String pdfId,
    FileStat stat,
  ) async {
    PdfDocument? document;
    try {
      final bytes = await file.readAsBytes();
      document = PdfDocument(inputBytes: bytes);
      final pageCount = document.pages.count;
      final extracted = PdfTextExtractor(document).extractText();
      final normalized =
          extracted.replaceAll(RegExp(r'\r\n?'), '\n').replaceAll(
                RegExp(r'[ \t]+'),
                ' ',
              );
      final compact = normalized.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
      final preview = compact.length <= _textPreviewLength
          ? compact
          : compact.substring(0, _textPreviewLength);

      await _dbHelper.guardarDocumentoAi(
        pdfId: pdfId,
        extractedText: compact,
        previewText: preview,
        totalCharacters: compact.length,
        pageCount: pageCount,
        sourceSize: stat.size,
        sourceModifiedMs: stat.modified.millisecondsSinceEpoch,
      );
      await _dbHelper.actualizarTotalPaginas(pdfId, pageCount);
    } catch (e) {
      debugPrint('No se pudo indexar texto para ${file.path}: $e');
    } finally {
      document?.dispose();
    }
  }

  Future<ProcessPdfResult> procesarPdfFile(File file) async {
    try {
      if (!await file.exists()) {
        return const ProcessPdfResult(status: ScanProcessStatus.failed);
      }

      final stat = await file.stat();
      final metadata = _buildScanMetadata(stat);

      final existentePorRuta = await _dbHelper.obtenerLibroPorRuta(file.path);
      if (existentePorRuta != null) {
        if (_isUnchangedByMetadata(existentePorRuta, stat)) {
          final aiDocument =
              await _dbHelper.obtenerDocumentoAi(existentePorRuta.pdfId);
          if (!_isTextIndexCurrent(existentePorRuta, stat, aiDocument)) {
            await _indexPdfText(file, existentePorRuta.pdfId, stat);
          }
          return ProcessPdfResult(
            status: ScanProcessStatus.existing,
            libro: existentePorRuta,
          );
        }

        // Mantener el mismo pdfId por ruta evita perder anotaciones ligadas al libro.
        await _dbHelper.actualizarMetadataLibro(
            existentePorRuta.pdfId, metadata);
        await _generarPortadaSiFalta(existentePorRuta);
        await _indexPdfText(file, existentePorRuta.pdfId, stat);
        return ProcessPdfResult(
          status: ScanProcessStatus.existing,
          libro: existentePorRuta,
        );
      }

      final pdfId = await PdfHash.generateFileHash(file);

      Libro? existente = await _dbHelper.obtenerLibro(pdfId);
      if (existente != null) {
        await _generarPortadaSiFalta(existente);
        final aiDocument = await _dbHelper.obtenerDocumentoAi(existente.pdfId);
        if (!_isTextIndexCurrent(existente, stat, aiDocument)) {
          await _indexPdfText(file, existente.pdfId, stat);
        }
        return ProcessPdfResult(
          status: ScanProcessStatus.existing,
          libro: existente,
        );
      }

      final libro = Libro(
        pdfId: pdfId,
        nombre: file.path.split('/').last,
        ruta: file.path,
        tamano: stat.size,
        fechaAgregado: DateTime.now(),
        totalPaginas: 0,
        metadata: metadata,
      );

      await _dbHelper.insertarLibro(libro);
      await _generarPortadaSiFalta(libro);
      await _indexPdfText(file, libro.pdfId, stat);
      return ProcessPdfResult(status: ScanProcessStatus.added, libro: libro);
    } catch (e) {
      debugPrint('Error procesando PDF ${file.path}: $e');
      return const ProcessPdfResult(status: ScanProcessStatus.failed);
    }
  }

  Future<void> _generarPortadaSiFalta(Libro libro) async {
    if (libro.portada != null) return;

    try {
      final thumbnail =
          await _coverService.renderFirstPageThumbnail(libro.ruta);
      if (thumbnail != null && thumbnail.isNotEmpty) {
        await _dbHelper.actualizarPortada(libro.pdfId, thumbnail);
      }
    } catch (e) {
      debugPrint('No se pudo generar portada para ${libro.ruta}: $e');
    }
  }

  Future<int> generarPortadasPendientes({int limit = 20}) async {
    final libros = await _dbHelper.obtenerLibros();
    final pendientes = libros.where((l) => l.portada == null).take(limit);
    int generadas = 0;

    for (final libro in pendientes) {
      final file = File(libro.ruta);
      if (!await file.exists()) continue;

      final thumb = await _coverService.renderFirstPageThumbnail(libro.ruta);
      if (thumb != null && thumb.isNotEmpty) {
        await _dbHelper.actualizarPortada(libro.pdfId, thumb);
        generadas++;
      }
    }

    return generadas;
  }

  Future<int> generarIndicesTextoPendientes({int limit = 10}) async {
    final libros = await _dbHelper.obtenerLibros();
    int indexados = 0;

    for (final libro in libros) {
      if (indexados >= limit) break;

      final file = File(libro.ruta);
      if (!await file.exists()) continue;

      final stat = await file.stat();
      final aiDocument = await _dbHelper.obtenerDocumentoAi(libro.pdfId);
      if (_isTextIndexCurrent(libro, stat, aiDocument)) {
        continue;
      }

      await _indexPdfText(file, libro.pdfId, stat);
      indexados++;
    }

    return indexados;
  }

  Future<Libro?> agregarPdfManual(String ruta) async {
    final file = File(ruta);
    if (await file.exists()) {
      final result = await procesarPdfFile(file);
      return result.libro;
    }
    return null;
  }

  Future<ScanResult> escanearCarpetasComunes({
    void Function(ScanProgress progress)? onProgress,
  }) async {
    int scannedFiles = 0;
    int foundPdfs = 0;
    int added = 0;
    int existing = 0;
    int failed = 0;

    final Set<String> rutasProcesadas = <String>{};

    for (var carpeta in AppConstants.defaultScanPaths) {
      await for (final archivo in _streamPdfFiles(carpeta)) {
        scannedFiles++;

        final normalizedPath = archivo.absolute.path;
        if (!rutasProcesadas.add(normalizedPath)) {
          continue;
        }

        foundPdfs++;
        final processResult = await procesarPdfFile(archivo);
        switch (processResult.status) {
          case ScanProcessStatus.added:
            added++;
            break;
          case ScanProcessStatus.existing:
            existing++;
            break;
          case ScanProcessStatus.failed:
            failed++;
            break;
        }

        if (onProgress != null &&
            (foundPdfs == 1 || foundPdfs % _progressStep == 0)) {
          onProgress(
            ScanProgress(
              scannedFiles: scannedFiles,
              foundPdfs: foundPdfs,
              added: added,
              existing: existing,
              failed: failed,
              currentPath: archivo.path,
            ),
          );
        }
      }
    }

    final removedMissing = await limpiarLibrosNoExistentes();

    onProgress?.call(
      ScanProgress(
        scannedFiles: scannedFiles,
        foundPdfs: foundPdfs,
        added: added,
        existing: existing,
        failed: failed,
        currentPath: null,
      ),
    );

    return ScanResult(
      scannedFiles: scannedFiles,
      foundPdfs: foundPdfs,
      added: added,
      existing: existing,
      failed: failed,
      removedMissing: removedMissing,
    );
  }

  Future<int> limpiarLibrosNoExistentes() async {
    final libros = await _dbHelper.obtenerLibros();
    int eliminados = 0;

    for (var libro in libros) {
      final file = File(libro.ruta);
      if (!await file.exists()) {
        await _dbHelper.eliminarLibro(libro.pdfId);
        eliminados++;
      }
    }

    return eliminados;
  }
}
