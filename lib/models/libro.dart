import 'dart:convert';
import 'dart:typed_data';

class Libro {
  final int? id;
  final String pdfId;
  final String nombre;
  final String ruta;
  final int? tamano;
  final DateTime? fechaAgregado;
  final DateTime? ultimaLectura;
  final int paginaActual;
  final int totalPaginas;
  final Uint8List? portada;
  final Map<String, dynamic>? metadata;
  final bool favorito;
  final String categoria;

  Libro({
    this.id,
    required this.pdfId,
    required this.nombre,
    required this.ruta,
    this.tamano,
    this.fechaAgregado,
    this.ultimaLectura,
    this.paginaActual = 1,
    this.totalPaginas = 0,
    this.portada,
    this.metadata,
    this.favorito = false,
    this.categoria = 'General',
  });

  String get tamanoFormateado {
    if (tamano == null) return 'N/A';
    final bytes = tamano!;
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(1)} GB';
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'pdf_id': pdfId,
      'nombre': nombre,
      'ruta': ruta,
      'tamano': tamano,
      'fecha_agregado': fechaAgregado?.toIso8601String(),
      'ultima_lectura': ultimaLectura?.toIso8601String(),
      'pagina_actual': paginaActual,
      'total_paginas': totalPaginas,
      'portada': portada,
      'metadata_json': metadata != null ? jsonEncode(metadata) : null,
      'favorito': favorito ? 1 : 0,
      'categoria': categoria,
    };
  }

  factory Libro.fromMap(Map<String, dynamic> map) {
    return Libro(
      id: map['id'],
      pdfId: map['pdf_id'],
      nombre: map['nombre'],
      ruta: map['ruta'],
      tamano: map['tamano'],
      fechaAgregado: map['fecha_agregado'] != null
          ? DateTime.parse(map['fecha_agregado'])
          : null,
      ultimaLectura: map['ultima_lectura'] != null
          ? DateTime.parse(map['ultima_lectura'])
          : null,
      paginaActual: (map['pagina_actual'] as int?) ?? 1,
      totalPaginas: (map['total_paginas'] as int?) ?? 0,
      portada: map['portada'] as Uint8List?,
      metadata: map['metadata_json'] != null
          ? Map<String, dynamic>.from(jsonDecode(map['metadata_json']))
          : null,
      favorito: (map['favorito'] as int? ?? 0) == 1,
      categoria: map['categoria'] ?? 'General',
    );
  }
}
