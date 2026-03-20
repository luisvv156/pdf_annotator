import 'dart:convert';
import 'dart:ui';

enum TipoAnotacion { highlight, underline, draw, strikeout, note }

class Anotacion {
  final int? id;
  final String pdfId;
  final int pagina;
  final TipoAnotacion tipo;
  final Color color;
  final List<Rect> coordenadas;
  final String? textoSeleccionado;
  final String? contenidoNota;
  final DateTime fechaCreacion;
  final Map<String, dynamic>? estilo;

  Anotacion({
    this.id,
    required this.pdfId,
    required this.pagina,
    required this.tipo,
    required this.color,
    required this.coordenadas,
    this.textoSeleccionado,
    this.contenidoNota,
    required this.fechaCreacion,
    this.estilo,
  });

  List<Map<String, double>> _coordenadasToJson() {
    return coordenadas
        .map((rect) => {
              'left': rect.left,
              'top': rect.top,
              'right': rect.right,
              'bottom': rect.bottom,
              'width': rect.width,
              'height': rect.height,
            })
        .toList();
  }

  static List<Rect> _coordenadasFromJson(List<dynamic> jsonList) {
    final rects = <Rect>[];
    for (final item in jsonList) {
      if (item is! Map) continue;
      final left = (item['left'] as num?)?.toDouble() ?? 0;
      final top = (item['top'] as num?)?.toDouble() ?? 0;
      final width = (item['width'] as num?)?.toDouble() ?? 0;
      final height = (item['height'] as num?)?.toDouble() ?? 0;
      if (width <= 0 || height <= 0) continue;
      rects.add(Rect.fromLTWH(left, top, width, height));
    }
    return rects;
  }

  static TipoAnotacion _tipoFromString(dynamic rawType) {
    final type = rawType?.toString() ?? '';
    for (final value in TipoAnotacion.values) {
      if (value.name == type) return value;
    }
    return TipoAnotacion.highlight;
  }

  static Color _colorFromDb(dynamic rawColor) {
    final hex = (rawColor?.toString().trim() ?? '').replaceAll('#', '');
    if (hex.isEmpty) return const Color(0xFFFFFF00);

    final normalized = hex.length <= 6 ? 'FF${hex.padLeft(6, '0')}' : hex;
    try {
      return Color(int.parse(normalized, radix: 16));
    } catch (_) {
      return const Color(0xFFFFFF00);
    }
  }

  static List<Rect> _parseCoordinates(dynamic rawCoordinates) {
    try {
      final decoded = jsonDecode(rawCoordinates?.toString() ?? '[]');
      if (decoded is List<dynamic>) {
        final rects = _coordenadasFromJson(decoded);
        if (rects.isNotEmpty) return rects;
      }
    } catch (_) {
      // Ignorar y usar fallback.
    }
    return const [Rect.fromLTWH(0.05, 0.05, 0.08, 0.05)];
  }

  static DateTime _parseDate(dynamic rawDate) {
    final value = rawDate?.toString();
    if (value == null || value.isEmpty) return DateTime.now();
    return DateTime.tryParse(value) ?? DateTime.now();
  }

  Map<String, dynamic> toMap() {
    final colorHex =
        color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2);
    return {
      'id': id,
      'pdf_id': pdfId,
      'pagina': pagina,
      'tipo': tipo.toString().split('.').last,
      'color': colorHex,
      'coordenadas_json': jsonEncode(_coordenadasToJson()),
      'texto_seleccionado': textoSeleccionado,
      'contenido_nota': contenidoNota,
      'fecha_creacion': fechaCreacion.toIso8601String(),
      'estilo_json': estilo != null ? jsonEncode(estilo) : null,
    };
  }

  factory Anotacion.fromMap(Map<String, dynamic> map) {
    return Anotacion(
      id: map['id'],
      pdfId: map['pdf_id'],
      pagina: map['pagina'],
      tipo: _tipoFromString(map['tipo']),
      color: _colorFromDb(map['color']),
      coordenadas: _parseCoordinates(map['coordenadas_json']),
      textoSeleccionado: map['texto_seleccionado'],
      contenidoNota: map['contenido_nota'],
      fechaCreacion: _parseDate(map['fecha_creacion']),
      estilo: map['estilo_json'] != null
          ? jsonDecode(map['estilo_json']) as Map<String, dynamic>?
          : null,
    );
  }
}
