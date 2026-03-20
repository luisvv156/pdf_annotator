class Marcador {
  final int? id;
  final String pdfId;
  final int pagina;
  final String? titulo;
  final String? descripcion;
  final DateTime fechaCreacion;

  Marcador({
    this.id,
    required this.pdfId,
    required this.pagina,
    this.titulo,
    this.descripcion,
    required this.fechaCreacion,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'pdf_id': pdfId,
      'pagina': pagina,
      'titulo': titulo,
      'descripcion': descripcion,
      'fecha_creacion': fechaCreacion.toIso8601String(),
    };
  }

  factory Marcador.fromMap(Map<String, dynamic> map) {
    return Marcador(
      id: map['id'],
      pdfId: map['pdf_id'],
      pagina: map['pagina'],
      titulo: map['titulo'],
      descripcion: map['descripcion'],
      fechaCreacion: DateTime.parse(map['fecha_creacion']),
    );
  }
}