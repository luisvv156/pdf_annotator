import 'dart:math' as math;

import '../database/database_helper.dart';
import '../models/ai_insights.dart';
import '../models/anotacion.dart';
import '../models/libro.dart';
import 'ai_remote_service.dart';

class AiInsightsService {
  AiInsightsService({
    DatabaseHelper? dbHelper,
    AiRemoteService? remoteService,
  })  : _dbHelper = dbHelper ?? DatabaseHelper(),
        _remoteService = remoteService ?? const AiRemoteService();

  final DatabaseHelper _dbHelper;
  final AiRemoteService _remoteService;

  static const Set<String> _stopWords = {
    'a',
    'al',
    'algo',
    'algun',
    'alguna',
    'algunas',
    'algunos',
    'ante',
    'como',
    'con',
    'contra',
    'cual',
    'cuando',
    'de',
    'del',
    'desde',
    'donde',
    'el',
    'ella',
    'ellas',
    'ellos',
    'en',
    'entre',
    'era',
    'eran',
    'eres',
    'es',
    'esa',
    'esas',
    'ese',
    'eso',
    'esos',
    'esta',
    'estas',
    'este',
    'esto',
    'estos',
    'fue',
    'ha',
    'han',
    'hasta',
    'hay',
    'la',
    'las',
    'le',
    'les',
    'lo',
    'los',
    'mas',
    'más',
    'mi',
    'mis',
    'muy',
    'no',
    'nos',
    'o',
    'para',
    'pero',
    'por',
    'que',
    'qué',
    'se',
    'ser',
    'si',
    'sin',
    'sobre',
    'su',
    'sus',
    'te',
    'tema',
    'temas',
    'tu',
    'tus',
    'un',
    'una',
    'unas',
    'uno',
    'unos',
    'y',
    'ya',
  };

  Future<AiLibraryInsight> buildLibraryInsight() async {
    final libros = await _dbHelper.obtenerLibros();
    final categoryCount = <String, int>{};
    final topicCount = <String, int>{};
    final candidates = <({Libro libro, int score, List<String> tags})>[];
    int indexedBooks = 0;
    int annotatedBooks = 0;
    int totalAnnotations = 0;
    int totalNotes = 0;
    int totalIndexedCharacters = 0;

    for (final libro in libros) {
      final category =
          libro.categoria.trim().isEmpty ? 'General' : libro.categoria;
      categoryCount.update(category, (value) => value + 1, ifAbsent: () => 1);

      final anotaciones = await _dbHelper.obtenerTodasAnotaciones(libro.pdfId);
      final aiDocument = await _dbHelper.obtenerDocumentoAi(libro.pdfId);
      final extractedText = _usableExtractedText(aiDocument);

      if (extractedText.isNotEmpty) {
        indexedBooks++;
        totalIndexedCharacters += extractedText.length;
      }
      if (anotaciones.isNotEmpty) {
        annotatedBooks++;
      }

      totalAnnotations += anotaciones.length;
      totalNotes +=
          anotaciones.where((a) => a.tipo == TipoAnotacion.note).length;

      final tags = _extractKeywordsFromBook(
        libro,
        anotaciones,
        extractedText: extractedText,
        limit: 4,
      );
      for (final tag in tags) {
        topicCount.update(tag, (value) => value + 1, ifAbsent: () => 1);
      }

      final score = _scoreBook(libro, anotaciones, extractedText);
      candidates.add((libro: libro, score: score, tags: tags));
    }

    final sortedCategories = categoryCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedTopics = topicCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    candidates.sort((a, b) => b.score.compareTo(a.score));

    return AiLibraryInsight(
      headline: _buildLibraryHeadline(
        totalBooks: libros.length,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
      ),
      overview: _buildLibraryOverview(
        totalBooks: libros.length,
        favoriteBooks: libros.where((libro) => libro.favorito).length,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
        totalAnnotations: totalAnnotations,
        topTopics: sortedTopics.take(3).map((item) => item.key).toList(),
      ),
      maturityLabel: _buildMaturityLabel(
        totalBooks: libros.length,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
      ),
      totalBooks: libros.length,
      favoriteBooks: libros.where((libro) => libro.favorito).length,
      annotatedBooks: annotatedBooks,
      indexedBooks: indexedBooks,
      totalAnnotations: totalAnnotations,
      totalNotes: totalNotes,
      totalIndexedCharacters: totalIndexedCharacters,
      topTopics: sortedTopics.take(8).map((item) => item.key).toList(),
      strengths: _buildLibraryStrengths(
        totalBooks: libros.length,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
        totalAnnotations: totalAnnotations,
      ),
      risks: _buildLibraryRisks(
        totalBooks: libros.length,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
      ),
      focusAreas: _buildLibraryFocusAreas(
        totalBooks: libros.length,
        indexedBooks: indexedBooks,
        totalAnnotations: totalAnnotations,
      ),
      categories: sortedCategories
          .take(6)
          .map((item) => AiCategoryInsight(name: item.key, count: item.value))
          .toList(),
      recommendations: candidates.take(5).map((item) {
        return AiRecommendation(
          libro: item.libro,
          reason: _buildRecommendationReason(item.libro, item.score),
          status: _buildRecommendationStatus(item.libro, item.score),
          tags: item.tags,
        );
      }).toList(),
    );
  }

  Future<AiBookInsight> buildBookInsight(Libro libro) async {
    final anotaciones = await _dbHelper.obtenerTodasAnotaciones(libro.pdfId);
    final aiDocument = await _dbHelper.obtenerDocumentoAi(libro.pdfId);
    final extractedText = _usableExtractedText(aiDocument);
    final tags = _extractKeywordsFromBook(
      libro,
      anotaciones,
      extractedText: extractedText,
      limit: 6,
    );
    final extractedCharacters = extractedText.length;
    final indexedPageCount = _intValue(aiDocument?['page_count']);
    final noteCount =
        anotaciones.where((item) => item.tipo == TipoAnotacion.note).length;
    final highlightCount = anotaciones
        .where((item) => item.tipo == TipoAnotacion.highlight)
        .length;
    final underlineCount = anotaciones
        .where((item) => item.tipo == TipoAnotacion.underline)
        .length;
    final confidenceScore = _calculateConfidenceScore(
      extractedCharacters: extractedCharacters,
      annotationCount: anotaciones.length,
      noteCount: noteCount,
      pageCount: indexedPageCount > 0 ? indexedPageCount : libro.totalPaginas,
    );
    final studyScore = _calculateStudyScore(
      libro: libro,
      annotationCount: anotaciones.length,
      noteCount: noteCount,
      extractedCharacters: extractedCharacters,
    );
    final extractionCoverage = _calculateExtractionCoverage(
      extractedCharacters: extractedCharacters,
      pageCount: indexedPageCount > 0 ? indexedPageCount : libro.totalPaginas,
    );

    final localInsight = AiBookInsight(
      libro: libro,
      headline: _buildBookHeadline(
        libro: libro,
        extractedText: extractedText,
        annotations: anotaciones.length,
      ),
      overview: _buildBookOverview(
        libro: libro,
        extractedText: extractedText,
        tags: tags,
        confidenceScore: confidenceScore,
      ),
      diagnosis: _buildDiagnosis(
        libro: libro,
        extractedText: extractedText,
        annotationCount: anotaciones.length,
        noteCount: noteCount,
        studyScore: studyScore,
      ),
      suggestedCategory: _suggestCategory(libro, tags),
      profileLabel: _buildProfileLabel(
        extractedText: extractedText,
        annotationCount: anotaciones.length,
        noteCount: noteCount,
      ),
      readinessLabel: _buildReadinessLabel(
        extractedText: extractedText,
        annotationCount: anotaciones.length,
      ),
      confidenceScore: confidenceScore,
      studyScore: studyScore,
      extractionCoverage: extractionCoverage,
      extractedCharacters: extractedCharacters,
      indexedPageCount:
          indexedPageCount > 0 ? indexedPageCount : libro.totalPaginas,
      annotationCount: anotaciones.length,
      noteCount: noteCount,
      highlightCount: highlightCount,
      underlineCount: underlineCount,
      tags: tags,
      strengths: _buildStrengths(
        libro: libro,
        extractedText: extractedText,
        annotationCount: anotaciones.length,
        noteCount: noteCount,
      ),
      risks: _buildRisks(
        libro: libro,
        extractedText: extractedText,
        annotationCount: anotaciones.length,
      ),
      evidence: _buildEvidence(
        extractedText: extractedText,
        anotaciones: anotaciones,
        tags: tags,
      ),
      actionPlan: _buildActionPlan(
        libro: libro,
        extractedText: extractedText,
        annotationCount: anotaciones.length,
        noteCount: noteCount,
        tags: tags,
      ),
      studyPrompts: _buildStudyPrompts(
        libro: libro,
        extractedText: extractedText,
        anotaciones: anotaciones,
        tags: tags,
      ),
    );

    final remotePatch = await _remoteService.generateBookInsight(
      libro: libro,
      extractedText: extractedText,
      anotaciones: anotaciones,
    );
    if (remotePatch == null) {
      return localInsight;
    }
    return _mergeRemotePatch(localInsight, remotePatch);
  }

  AiBookInsight _mergeRemotePatch(
    AiBookInsight base,
    AiRemoteBookInsightPatch patch,
  ) {
    return AiBookInsight(
      libro: base.libro,
      headline: patch.headline ?? base.headline,
      overview: patch.overview ?? base.overview,
      diagnosis: patch.diagnosis ?? base.diagnosis,
      suggestedCategory: patch.suggestedCategory ?? base.suggestedCategory,
      profileLabel: patch.profileLabel ?? base.profileLabel,
      readinessLabel: patch.readinessLabel ?? base.readinessLabel,
      confidenceScore: patch.confidenceScore ?? base.confidenceScore,
      studyScore: patch.studyScore ?? base.studyScore,
      extractionCoverage: base.extractionCoverage,
      extractedCharacters: base.extractedCharacters,
      indexedPageCount: base.indexedPageCount,
      annotationCount: base.annotationCount,
      noteCount: base.noteCount,
      highlightCount: base.highlightCount,
      underlineCount: base.underlineCount,
      tags: patch.tags ?? base.tags,
      strengths: patch.strengths ?? base.strengths,
      risks: patch.risks ?? base.risks,
      evidence: patch.evidence ?? base.evidence,
      actionPlan: patch.actionPlan ?? base.actionPlan,
      studyPrompts: patch.studyPrompts ?? base.studyPrompts,
    );
  }

  List<String> _extractKeywordsFromBook(
    Libro libro,
    List<Anotacion> anotaciones, {
    required String extractedText,
    int limit = 6,
  }) {
    final frequency = <String, int>{};
    final buffer = StringBuffer()
      ..write(libro.nombre)
      ..write(' ')
      ..write(libro.categoria)
      ..write(' ')
      ..write(_truncate(extractedText, 14000));

    for (final anotacion in anotaciones) {
      final text = _annotationText(anotacion);
      if (text.isNotEmpty) {
        buffer
          ..write(' ')
          ..write(text);
      }
    }

    for (final token in _tokenize(buffer.toString())) {
      frequency.update(token, (value) => value + 1, ifAbsent: () => 1);
    }

    final sorted = frequency.entries.toList()
      ..sort((a, b) {
        final countOrder = b.value.compareTo(a.value);
        if (countOrder != 0) return countOrder;
        return a.key.compareTo(b.key);
      });

    return sorted.take(limit).map((item) => _capitalize(item.key)).toList();
  }

  Iterable<String> _tokenize(String text) sync* {
    final normalized =
        text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9áéíóúüñ\s]+'), ' ');
    for (final token in normalized.split(RegExp(r'\s+'))) {
      final cleaned = token.trim();
      if (cleaned.length < 4 || _stopWords.contains(cleaned)) {
        continue;
      }
      yield cleaned;
    }
  }

  String _usableExtractedText(Map<String, dynamic>? aiDocument) {
    final text = aiDocument?['extracted_text']?.toString() ?? '';
    return text.trim();
  }

  String _annotationText(Anotacion anotacion) {
    final pieces = <String>[
      anotacion.textoSeleccionado ?? '',
      anotacion.contenidoNota ?? '',
    ]..removeWhere((value) => value.trim().isEmpty);
    return pieces.join(' ').trim();
  }

  int _scoreBook(
      Libro libro, List<Anotacion> anotaciones, String extractedText) {
    var score = 0;
    score += math.min(extractedText.length ~/ 1200, 28);
    score += anotaciones.length * 5;
    score +=
        anotaciones.where((item) => item.tipo == TipoAnotacion.note).length * 8;
    score += libro.favorito ? 12 : 0;
    score += math.min(libro.paginaActual, 40);
    return score;
  }

  double _calculateConfidenceScore({
    required int extractedCharacters,
    required int annotationCount,
    required int noteCount,
    required int pageCount,
  }) {
    final extractionWeight = math.min(extractedCharacters / 16000, 1.0) * 60;
    final annotationWeight = math.min(annotationCount / 8, 1.0) * 20;
    final noteWeight = math.min(noteCount / 4, 1.0) * 12;
    final structureWeight = pageCount > 0 ? 8.0 : 0.0;
    return (extractionWeight + annotationWeight + noteWeight + structureWeight)
        .clamp(0, 100)
        .toDouble();
  }

  double _calculateStudyScore({
    required Libro libro,
    required int annotationCount,
    required int noteCount,
    required int extractedCharacters,
  }) {
    final readingWeight = math.min(libro.paginaActual / 25, 1.0) * 20;
    final annotationWeight = math.min(annotationCount / 10, 1.0) * 35;
    final noteWeight = math.min(noteCount / 5, 1.0) * 25;
    final extractionWeight = extractedCharacters > 0 ? 20.0 : 0.0;
    return (readingWeight + annotationWeight + noteWeight + extractionWeight)
        .clamp(0, 100)
        .toDouble();
  }

  double _calculateExtractionCoverage({
    required int extractedCharacters,
    required int pageCount,
  }) {
    if (pageCount <= 0) {
      return extractedCharacters > 0 ? 0.6 : 0;
    }
    final charsPerPage = extractedCharacters / pageCount;
    return (charsPerPage / 1700).clamp(0, 1).toDouble();
  }

  String _buildLibraryHeadline({
    required int totalBooks,
    required int indexedBooks,
    required int annotatedBooks,
  }) {
    if (totalBooks == 0) {
      return 'La IA aun no tiene biblioteca para analizar';
    }
    if (indexedBooks == totalBooks && annotatedBooks > 0) {
      return 'La biblioteca ya tiene una base analizable';
    }
    if (indexedBooks > 0) {
      return 'La biblioteca esta en fase de consolidacion';
    }
    return 'La biblioteca necesita indexacion para despegar';
  }

  String _buildLibraryOverview({
    required int totalBooks,
    required int favoriteBooks,
    required int indexedBooks,
    required int annotatedBooks,
    required int totalAnnotations,
    required List<String> topTopics,
  }) {
    if (totalBooks == 0) {
      return 'Agrega documentos para que el asistente pueda detectar temas, prioridades y riesgos de estudio.';
    }
    final topics = topTopics.isEmpty
        ? 'sin temas dominantes todavia'
        : 'con foco en ${topTopics.join(', ')}';
    return 'La biblioteca contiene $totalBooks documentos, $indexedBooks ya indexados por IA, $annotatedBooks con anotaciones y $favoriteBooks favoritos. El sistema observa $totalAnnotations señales de lectura, $topics.';
  }

  String _buildMaturityLabel({
    required int totalBooks,
    required int indexedBooks,
    required int annotatedBooks,
  }) {
    if (totalBooks == 0) return 'Sin base';
    final indexingRatio = indexedBooks / totalBooks;
    final annotationRatio = annotatedBooks / totalBooks;
    if (indexingRatio >= 0.8 && annotationRatio >= 0.35) {
      return 'Madura';
    }
    if (indexingRatio >= 0.5) {
      return 'En crecimiento';
    }
    return 'Temprana';
  }

  List<String> _buildLibraryStrengths({
    required int totalBooks,
    required int indexedBooks,
    required int annotatedBooks,
    required int totalAnnotations,
  }) {
    final strengths = <String>[];
    if (indexedBooks > 0) {
      strengths.add(
          '$indexedBooks documentos ya tienen texto indexado y permiten analisis real de contenido.');
    }
    if (annotatedBooks > 0) {
      strengths.add(
          '$annotatedBooks documentos aportan señales humanas de estudio mediante anotaciones.');
    }
    if (totalAnnotations >= 10) {
      strengths.add(
          'La biblioteca ya acumula suficiente actividad para sugerir prioridades con mas criterio.');
    }
    if (strengths.isEmpty && totalBooks > 0) {
      strengths.add(
          'La estructura base esta lista: ahora hace falta generar mas contenido util para la IA.');
    }
    return strengths.take(3).toList();
  }

  List<String> _buildLibraryRisks({
    required int totalBooks,
    required int indexedBooks,
    required int annotatedBooks,
  }) {
    final risks = <String>[];
    if (totalBooks == 0) {
      risks.add(
          'No hay documentos cargados, por lo que la IA no tiene contexto real.');
      return risks;
    }
    if (indexedBooks < totalBooks) {
      risks.add(
          '${totalBooks - indexedBooks} documentos aun no tienen texto indexado, lo que limita la precision del analisis.');
    }
    if (annotatedBooks == 0) {
      risks.add(
          'No hay anotaciones; falta señal de uso para priorizar estudio o repaso.');
    } else if (annotatedBooks < math.max(1, totalBooks ~/ 4)) {
      risks.add(
          'Solo una parte pequeña de la biblioteca tiene anotaciones, lo que puede sesgar las recomendaciones.');
    }
    return risks.take(3).toList();
  }

  List<String> _buildLibraryFocusAreas({
    required int totalBooks,
    required int indexedBooks,
    required int totalAnnotations,
  }) {
    final focus = <String>[];
    if (indexedBooks < totalBooks) {
      focus.add('Completar la indexacion de texto de todos los PDFs.');
    }
    if (totalAnnotations < math.max(3, totalBooks * 2)) {
      focus.add('Aumentar notas y resaltados en los documentos prioritarios.');
    }
    focus.add(
        'Concentrar la biblioteca en categorias mas claras y menos residuales.');
    return focus.take(3).toList();
  }

  String _buildRecommendationReason(Libro libro, int score) {
    if (score >= 90) {
      return 'Tiene mucha actividad, contenido indexado y señales claras para profundizar.';
    }
    if (libro.favorito) {
      return 'Ya esta marcado como favorito y conviene mantenerlo en el radar.';
    }
    if (libro.paginaActual > 1) {
      return 'Tiene avance de lectura y probablemente sea facil retomarlo.';
    }
    return 'Aporta suficiente contexto para convertirlo en una lectura activa.';
  }

  String _buildRecommendationStatus(Libro libro, int score) {
    if (score >= 90) return 'Retomar ya';
    if (libro.favorito) return 'Seguir de cerca';
    if (libro.paginaActual > 1) return 'Reactivar';
    return 'Explorar';
  }

  String _buildBookHeadline({
    required Libro libro,
    required String extractedText,
    required int annotations,
  }) {
    if (extractedText.isNotEmpty && annotations >= 3) {
      return 'Analisis consistente de ${libro.nombre}';
    }
    if (extractedText.isNotEmpty) {
      return 'Documento indexado y listo para profundizar';
    }
    if (annotations > 0) {
      return 'Analisis apoyado principalmente en anotaciones';
    }
    return 'Documento con señal limitada';
  }

  String _buildBookOverview({
    required Libro libro,
    required String extractedText,
    required List<String> tags,
    required double confidenceScore,
  }) {
    final sourceLabel = extractedText.isNotEmpty
        ? 'texto real del PDF'
        : 'metadatos y marcas de lectura';
    final focus = tags.isEmpty ? 'tema aun difuso' : tags.take(3).join(', ');
    return 'La IA esta trabajando con $sourceLabel, muestra un nivel de confianza de ${confidenceScore.toStringAsFixed(0)}% y detecta foco en $focus para el documento ${libro.nombre}.';
  }

  String _buildDiagnosis({
    required Libro libro,
    required String extractedText,
    required int annotationCount,
    required int noteCount,
    required double studyScore,
  }) {
    if (extractedText.isEmpty && annotationCount == 0) {
      return 'El documento aun no ofrece suficiente material para una lectura asistida seria. La prioridad es obtener texto util o generar primeras anotaciones.';
    }
    if (extractedText.isNotEmpty && annotationCount == 0) {
      return 'El contenido ya es analizable, pero todavia falta señal humana. La IA puede resumirlo, aunque aun no sabe que partes consideras importantes.';
    }
    if (noteCount == 0 && annotationCount >= 3) {
      return 'Hay actividad de lectura, pero casi todo esta en resaltados. El siguiente salto de calidad es convertir parte de esa actividad en notas interpretativas.';
    }
    return 'El documento combina contenido indexado y señales de estudio. Con un score de ${studyScore.toStringAsFixed(0)}/100, ya puede tratarse como material de trabajo serio.';
  }

  String _buildProfileLabel({
    required String extractedText,
    required int annotationCount,
    required int noteCount,
  }) {
    if (extractedText.isNotEmpty && noteCount >= 2) {
      return 'Documento de trabajo';
    }
    if (extractedText.isNotEmpty && annotationCount > 0) {
      return 'Lectura activa';
    }
    if (extractedText.isNotEmpty) return 'Base analizable';
    if (annotationCount > 0) return 'Solo señales manuales';
    return 'Sin contexto suficiente';
  }

  String _buildReadinessLabel({
    required String extractedText,
    required int annotationCount,
  }) {
    if (extractedText.isNotEmpty && annotationCount >= 3) {
      return 'Listo para estudio';
    }
    if (extractedText.isNotEmpty) return 'Listo para resumen';
    if (annotationCount > 0) return 'Listo para consolidacion';
    return 'Pendiente de preparar';
  }

  List<String> _buildStrengths({
    required Libro libro,
    required String extractedText,
    required int annotationCount,
    required int noteCount,
  }) {
    final strengths = <String>[];
    if (extractedText.isNotEmpty) {
      strengths.add(
          'La IA ya dispone de texto real del PDF para analizar contenido y no solo nombres o categorias.');
    }
    if (annotationCount > 0) {
      strengths.add(
          'El documento ya tiene señales de lectura que ayudan a priorizar fragmentos y temas.');
    }
    if (noteCount >= 2) {
      strengths.add(
          'Las notas manuales aportan contexto interpretativo y elevan la calidad del analisis.');
    }
    if (libro.favorito) {
      strengths.add(
          'El documento esta marcado como favorito, lo que refuerza su prioridad de seguimiento.');
    }
    if (strengths.isEmpty) {
      strengths.add(
          'La principal fortaleza es que el documento ya esta en la biblioteca y puede empezar a enriquecerse.');
    }
    return strengths.take(4).toList();
  }

  List<String> _buildRisks({
    required Libro libro,
    required String extractedText,
    required int annotationCount,
  }) {
    final risks = <String>[];
    if (extractedText.isEmpty) {
      risks.add(
          'No hay texto extraido, por lo que el analisis depende de muy poca evidencia directa.');
    }
    if (annotationCount == 0) {
      risks.add(
          'No existen anotaciones que indiquen interes, dudas o prioridad real dentro del documento.');
    }
    if (libro.categoria == 'General' || libro.categoria.trim().isEmpty) {
      risks.add(
          'La clasificacion actual es demasiado amplia y dificulta organizar la biblioteca con criterio.');
    }
    if (risks.isEmpty) {
      risks.add(
          'No se observan riesgos graves; el siguiente paso es profundizar la calidad del estudio.');
    }
    return risks.take(4).toList();
  }

  List<AiEvidenceItem> _buildEvidence({
    required String extractedText,
    required List<Anotacion> anotaciones,
    required List<String> tags,
  }) {
    final evidence = <AiEvidenceItem>[];
    if (tags.isNotEmpty) {
      evidence.add(
        AiEvidenceItem(
          title: 'Temas detectados',
          snippet: tags.take(4).join(', '),
          sourceLabel: 'analisis del contenido',
        ),
      );
    }

    for (final anotacion in anotaciones.take(2)) {
      final text = _annotationText(anotacion);
      if (text.isEmpty) continue;
      evidence.add(
        AiEvidenceItem(
          title: 'Nota relevante',
          snippet: _compactSnippet(text, 150),
          sourceLabel: 'anotacion p.${anotacion.pagina}',
        ),
      );
    }

    for (final sentence in _sentencesFromText(extractedText).take(2)) {
      evidence.add(
        AiEvidenceItem(
          title: 'Fragmento del PDF',
          snippet: _compactSnippet(sentence, 160),
          sourceLabel: 'texto extraido',
        ),
      );
    }

    if (evidence.isEmpty) {
      evidence.add(
        const AiEvidenceItem(
          title: 'Evidencia insuficiente',
          snippet:
              'Todavia no hay texto ni anotaciones suficientes para fundamentar un criterio fuerte.',
          sourceLabel: 'sin base',
        ),
      );
    }
    return evidence.take(5).toList();
  }

  List<AiActionItem> _buildActionPlan({
    required Libro libro,
    required String extractedText,
    required int annotationCount,
    required int noteCount,
    required List<String> tags,
  }) {
    final actions = <AiActionItem>[];
    if (extractedText.isEmpty) {
      actions.add(
        const AiActionItem(
          title: 'Asegurar texto util',
          detail:
              'Reescanea el PDF o valida si el archivo contiene texto seleccionable para elevar la calidad del analisis.',
          priority: 'Alta',
        ),
      );
    }
    if (annotationCount < 3) {
      actions.add(
        const AiActionItem(
          title: 'Generar señal de lectura',
          detail:
              'Crea al menos 3 anotaciones en las secciones mas relevantes para que la IA distinga prioridad y contexto.',
          priority: 'Alta',
        ),
      );
    }
    if (annotationCount >= 3 && noteCount == 0) {
      actions.add(
        const AiActionItem(
          title: 'Convertir resaltados en notas',
          detail:
              'Añade una o dos notas interpretativas para pasar de marcacion visual a conocimiento utilizable.',
          priority: 'Media',
        ),
      );
    }
    if (libro.categoria == 'General' || libro.categoria.trim().isEmpty) {
      actions.add(
        AiActionItem(
          title: 'Aplicar categoria sugerida',
          detail:
              'La IA recomienda mover este documento a "${_suggestCategory(libro, tags)}" para mejorar su ubicacion en la biblioteca.',
          priority: 'Media',
        ),
      );
    }
    if (actions.isEmpty) {
      actions.add(
        const AiActionItem(
          title: 'Consolidar aprendizaje',
          detail:
              'El documento ya esta bien estructurado; el siguiente paso es exportar resumen o convertir notas en material de estudio.',
          priority: 'Baja',
        ),
      );
    }
    return actions.take(4).toList();
  }

  List<String> _buildStudyPrompts({
    required Libro libro,
    required String extractedText,
    required List<Anotacion> anotaciones,
    required List<String> tags,
  }) {
    final prompts = <String>[];
    for (final tag in tags.take(3)) {
      prompts.add(
          'Explica "$tag" con ejemplos concretos tomados de ${libro.nombre}.');
    }
    for (final anotacion in anotaciones.take(2)) {
      final text = _annotationText(anotacion);
      if (text.isEmpty) continue;
      prompts.add(
          '¿Por que este fragmento fue importante para ti: "${_trimQuestion(text)}"?');
    }
    if (prompts.length < 4) {
      for (final sentence in _sentencesFromText(extractedText).take(2)) {
        prompts.add(
            'Resume este fragmento en una idea util: "${_trimQuestion(sentence)}"');
      }
    }
    if (prompts.isEmpty) {
      prompts.add(
          '¿Cual parece ser la idea central del documento y que informacion falta para confirmarla?');
    }
    return prompts.take(5).toList();
  }

  String _suggestCategory(Libro libro, List<String> tags) {
    final corpus = '${libro.nombre} ${tags.join(' ')}'.toLowerCase();
    const rules = <String, List<String>>{
      'Tecnologia': [
        'software',
        'programacion',
        'codigo',
        'datos',
        'algoritmo',
        'sistema',
        'flutter',
        'api'
      ],
      'Negocios': [
        'negocio',
        'ventas',
        'marketing',
        'empresa',
        'finanzas',
        'liderazgo'
      ],
      'Ciencia': [
        'fisica',
        'quimica',
        'biologia',
        'investigacion',
        'cientifico',
        'laboratorio'
      ],
      'Educacion': [
        'aprendizaje',
        'didactica',
        'estudio',
        'docencia',
        'curso',
        'pedagogia'
      ],
      'Legal': [
        'ley',
        'norma',
        'contrato',
        'juridico',
        'articulo',
        'reglamento'
      ],
    };

    for (final entry in rules.entries) {
      if (entry.value.any(corpus.contains)) {
        return entry.key;
      }
    }
    return libro.categoria.trim().isEmpty ? 'General' : libro.categoria;
  }

  Iterable<String> _sentencesFromText(String text) sync* {
    if (text.trim().isEmpty) return;
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    for (final part in compact.split(RegExp(r'(?<=[.!?])\s+'))) {
      final sentence = part.trim();
      if (sentence.length >= 45) {
        yield sentence;
      }
    }
  }

  String _compactSnippet(String text, int limit) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= limit) return compact;
    return '${compact.substring(0, limit - 3)}...';
  }

  String _trimQuestion(String text) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= 72) return compact;
    return '${compact.substring(0, 69)}...';
  }

  String _truncate(String text, int maxLength) {
    if (text.length <= maxLength) return text;
    return text.substring(0, maxLength);
  }

  String _capitalize(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }

  int _intValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
