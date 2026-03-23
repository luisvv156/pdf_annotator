import 'dart:math' as math;

import '../database/database_helper.dart';
import '../models/ai_insights.dart';
import '../models/anotacion.dart';
import '../models/libro.dart';
import 'ai_engine_config.dart';

class _BookContext {
  final Libro libro;
  final List<Anotacion> anotaciones;
  final String extractedText;
  final List<String> tags;

  const _BookContext({
    required this.libro,
    required this.anotaciones,
    required this.extractedText,
    required this.tags,
  });
}

class AiInsightsService {
  AiInsightsService({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper();

  final DatabaseHelper _dbHelper;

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
    final contexts = await _loadBookContexts();
    final categoryCount = <String, int>{};
    final topicCount = <String, int>{};
    final candidates = <({Libro libro, int score, List<String> tags})>[];
    var indexedBooks = 0;
    var annotatedBooks = 0;
    var totalAnnotations = 0;
    var totalNotes = 0;
    var totalIndexedCharacters = 0;
    var favoriteBooks = 0;

    for (final context in contexts) {
      final libro = context.libro;
      final category =
          libro.categoria.trim().isEmpty ? 'General' : libro.categoria;
      categoryCount.update(category, (value) => value + 1, ifAbsent: () => 1);

      if (context.extractedText.isNotEmpty) {
        indexedBooks++;
        totalIndexedCharacters += context.extractedText.length;
      }
      if (context.anotaciones.isNotEmpty) {
        annotatedBooks++;
      }
      if (libro.favorito) {
        favoriteBooks++;
      }

      totalAnnotations += context.anotaciones.length;
      totalNotes += context.anotaciones
          .where((item) => item.tipo == TipoAnotacion.note)
          .length;

      for (final tag in context.tags) {
        topicCount.update(tag, (value) => value + 1, ifAbsent: () => 1);
      }

      candidates.add((
        libro: libro,
        score: _scoreBook(libro, context.anotaciones, context.extractedText),
        tags: context.tags,
      ));
    }

    final sortedCategories = categoryCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedTopics = topicCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    candidates.sort((a, b) => b.score.compareTo(a.score));

    final totalBooks = contexts.length;
    return AiLibraryInsight(
      engineLabel: AiEngineConfig.engineLabel,
      headline: _buildLibraryHeadline(
        totalBooks: totalBooks,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
      ),
      overview: _buildLibraryOverview(
        totalBooks: totalBooks,
        favoriteBooks: favoriteBooks,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
        totalAnnotations: totalAnnotations,
        topTopics: sortedTopics.take(3).map((item) => item.key).toList(),
      ),
      maturityLabel: _buildMaturityLabel(
        totalBooks: totalBooks,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
      ),
      totalBooks: totalBooks,
      favoriteBooks: favoriteBooks,
      annotatedBooks: annotatedBooks,
      indexedBooks: indexedBooks,
      totalAnnotations: totalAnnotations,
      totalNotes: totalNotes,
      totalIndexedCharacters: totalIndexedCharacters,
      topTopics: sortedTopics.take(8).map((item) => item.key).toList(),
      strengths: _buildLibraryStrengths(
        totalBooks: totalBooks,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
        totalAnnotations: totalAnnotations,
      ),
      risks: _buildLibraryRisks(
        totalBooks: totalBooks,
        indexedBooks: indexedBooks,
        annotatedBooks: annotatedBooks,
      ),
      focusAreas: _buildLibraryFocusAreas(
        totalBooks: totalBooks,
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
      smartCollections: _buildSmartCollections(
        totalBooks: totalBooks,
        indexedBooks: indexedBooks,
        contexts: contexts,
      ),
    );
  }

  Future<AiBookInsight> buildBookInsight(Libro libro) async {
    final contexts = await _loadBookContexts();
    final context = contexts.firstWhere(
      (item) => item.libro.pdfId == libro.pdfId,
      orElse: () => _BookContext(
        libro: libro,
        anotaciones: const [],
        extractedText: '',
        tags: const [],
      ),
    );

    final extractedCharacters = context.extractedText.length;
    final indexedPageCount =
        await _resolvePageCount(libro.pdfId, libro.totalPaginas);
    final noteCount = context.anotaciones
        .where((item) => item.tipo == TipoAnotacion.note)
        .length;
    final highlightCount = context.anotaciones
        .where((item) => item.tipo == TipoAnotacion.highlight)
        .length;
    final underlineCount = context.anotaciones
        .where((item) => item.tipo == TipoAnotacion.underline)
        .length;
    final confidenceScore = _calculateConfidenceScore(
      extractedCharacters: extractedCharacters,
      annotationCount: context.anotaciones.length,
      noteCount: noteCount,
      pageCount: indexedPageCount,
    );
    final studyScore = _calculateStudyScore(
      libro: libro,
      annotationCount: context.anotaciones.length,
      noteCount: noteCount,
      extractedCharacters: extractedCharacters,
    );
    final extractionCoverage = _calculateExtractionCoverage(
      extractedCharacters: extractedCharacters,
      pageCount: indexedPageCount,
    );

    return AiBookInsight(
      libro: libro,
      engineLabel: AiEngineConfig.engineLabel,
      headline: _buildBookHeadline(
        libro: libro,
        extractedText: context.extractedText,
        annotations: context.anotaciones.length,
      ),
      overview: _buildBookOverview(
        extractedText: context.extractedText,
        tags: context.tags,
        confidenceScore: confidenceScore,
      ),
      diagnosis: _buildDiagnosis(
        extractedText: context.extractedText,
        annotationCount: context.anotaciones.length,
        noteCount: noteCount,
        studyScore: studyScore,
      ),
      suggestedCategory: _suggestCategory(libro, context.tags),
      profileLabel: _buildProfileLabel(
        extractedText: context.extractedText,
        annotationCount: context.anotaciones.length,
        noteCount: noteCount,
      ),
      readinessLabel: _buildReadinessLabel(
        extractedText: context.extractedText,
        annotationCount: context.anotaciones.length,
      ),
      confidenceScore: confidenceScore,
      studyScore: studyScore,
      extractionCoverage: extractionCoverage,
      extractedCharacters: extractedCharacters,
      indexedPageCount: indexedPageCount,
      annotationCount: context.anotaciones.length,
      noteCount: noteCount,
      highlightCount: highlightCount,
      underlineCount: underlineCount,
      tags: context.tags,
      strengths: _buildStrengths(
        libro: libro,
        extractedText: context.extractedText,
        annotationCount: context.anotaciones.length,
        noteCount: noteCount,
      ),
      risks: _buildRisks(
        libro: libro,
        extractedText: context.extractedText,
        annotationCount: context.anotaciones.length,
      ),
      evidence: _buildEvidence(
        extractedText: context.extractedText,
        anotaciones: context.anotaciones,
        tags: context.tags,
      ),
      actionPlan: _buildActionPlan(
        libro: libro,
        extractedText: context.extractedText,
        annotationCount: context.anotaciones.length,
        noteCount: noteCount,
        tags: context.tags,
      ),
      studyPrompts: _buildStudyPrompts(
        libro: libro,
        extractedText: context.extractedText,
        anotaciones: context.anotaciones,
        tags: context.tags,
      ),
      relatedBooks: _buildRelatedBooks(
        current: context,
        allContexts: contexts,
      ),
    );
  }

  Future<List<_BookContext>> _loadBookContexts() async {
    final libros = await _dbHelper.obtenerLibros();
    final contexts = <_BookContext>[];

    for (final libro in libros) {
      final anotaciones = await _dbHelper.obtenerTodasAnotaciones(libro.pdfId);
      final aiDocument = await _dbHelper.obtenerDocumentoAi(libro.pdfId);
      final extractedText = _usableExtractedText(aiDocument);
      final tags = _extractKeywordsFromBook(
        libro,
        anotaciones,
        extractedText: extractedText,
        limit: 6,
      );
      contexts.add(
        _BookContext(
          libro: libro,
          anotaciones: anotaciones,
          extractedText: extractedText,
          tags: tags,
        ),
      );
    }

    return contexts;
  }

  Future<int> _resolvePageCount(String pdfId, int localPages) async {
    final aiDocument = await _dbHelper.obtenerDocumentoAi(pdfId);
    final remotePages = _intValue(aiDocument?['page_count']);
    return remotePages > 0 ? remotePages : localPages;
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
    Libro libro,
    List<Anotacion> anotaciones,
    String extractedText,
  ) {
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
    if (totalBooks == 0) return 'Biblioteca sin base analizable';
    if (indexedBooks == totalBooks && annotatedBooks > 0) {
      return 'Biblioteca lista para analisis';
    }
    if (indexedBooks > 0) return 'Biblioteca en consolidacion';
    return 'Biblioteca pendiente de indexacion';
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
      return 'Agrega documentos para activar analisis y recomendaciones.';
    }
    final topics = topTopics.isEmpty
        ? 'sin temas dominantes'
        : 'foco en ${topTopics.join(', ')}';
    return '$totalBooks PDFs, $indexedBooks indexados, $annotatedBooks anotados, $favoriteBooks favoritos y $totalAnnotations señales; $topics.';
  }

  String _buildMaturityLabel({
    required int totalBooks,
    required int indexedBooks,
    required int annotatedBooks,
  }) {
    if (totalBooks == 0) return 'Sin base';
    final indexingRatio = indexedBooks / totalBooks;
    final annotationRatio = annotatedBooks / totalBooks;
    if (indexingRatio >= 0.8 && annotationRatio >= 0.35) return 'Madura';
    if (indexingRatio >= 0.5) return 'En crecimiento';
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
      strengths.add('$indexedBooks documentos ya tienen texto indexado.');
    }
    if (annotatedBooks > 0) {
      strengths.add('$annotatedBooks documentos ya aportan señal de estudio.');
    }
    if (totalAnnotations >= 10) {
      strengths.add('Ya hay actividad suficiente para priorizar mejor.');
    }
    if (strengths.isEmpty && totalBooks > 0) {
      strengths.add('La base existe, pero aun falta mas señal util.');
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
      risks.add('No hay documentos cargados.');
      return risks;
    }
    if (indexedBooks < totalBooks) {
      risks.add(
          '${totalBooks - indexedBooks} documentos aun no estan indexados.');
    }
    if (annotatedBooks == 0) {
      risks.add('No hay anotaciones para priorizar estudio.');
    } else if (annotatedBooks < math.max(1, totalBooks ~/ 4)) {
      risks.add('La señal de anotaciones aun es baja.');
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
      focus.add('Completar la indexacion de texto.');
    }
    if (totalAnnotations < math.max(3, totalBooks * 2)) {
      focus.add('Aumentar notas en los documentos prioritarios.');
    }
    focus.add('Reducir la categoria General con clasificacion mas precisa.');
    return focus.take(3).toList();
  }

  List<AiSmartCollection> _buildSmartCollections({
    required int totalBooks,
    required int indexedBooks,
    required List<_BookContext> contexts,
  }) {
    final active = contexts
        .where((item) =>
            item.libro.paginaActual > 1 || item.anotaciones.isNotEmpty)
        .length;
    final general = contexts
        .where((item) =>
            item.libro.categoria.trim().isEmpty ||
            item.libro.categoria == 'General')
        .length;
    final favorites = contexts.where((item) => item.libro.favorito).length;

    return [
      AiSmartCollection(
        title: 'Lectura activa',
        description: 'Documentos con avance o anotaciones.',
        count: active,
      ),
      AiSmartCollection(
        title: 'Pendientes de indexar',
        description: 'PDFs que aun no tienen texto util.',
        count: math.max(0, totalBooks - indexedBooks),
      ),
      AiSmartCollection(
        title: 'Categoria General',
        description: 'Documentos que conviene reclasificar.',
        count: general,
      ),
      AiSmartCollection(
        title: 'Favoritos',
        description: 'Documentos marcados como importantes.',
        count: favorites,
      ),
    ];
  }

  String _buildRecommendationReason(Libro libro, int score) {
    if (score >= 90) return 'Buen candidato para trabajo activo.';
    if (libro.favorito) return 'Ya es favorito y conviene mantenerlo visible.';
    if (libro.paginaActual > 1) return 'Tiene avance y es facil de retomar.';
    return 'Tiene suficiente señal para explorarlo.';
  }

  String _buildRecommendationStatus(Libro libro, int score) {
    if (score >= 90) return 'Retomar ya';
    if (libro.favorito) return 'Seguir';
    if (libro.paginaActual > 1) return 'Reactivar';
    return 'Explorar';
  }

  String _buildBookHeadline({
    required Libro libro,
    required String extractedText,
    required int annotations,
  }) {
    if (extractedText.isNotEmpty && annotations >= 3) {
      return 'Analisis consistente';
    }
    if (extractedText.isNotEmpty) return 'Documento indexado';
    if (annotations > 0) return 'Analisis por anotaciones';
    return 'Señal limitada';
  }

  String _buildBookOverview({
    required String extractedText,
    required List<String> tags,
    required double confidenceScore,
  }) {
    final sourceLabel =
        extractedText.isNotEmpty ? 'texto real' : 'metadatos y anotaciones';
    final focus = tags.isEmpty ? 'tema aun difuso' : tags.take(3).join(', ');
    return 'Fuente: $sourceLabel. Confianza ${confidenceScore.toStringAsFixed(0)}%. Foco: $focus.';
  }

  String _buildDiagnosis({
    required String extractedText,
    required int annotationCount,
    required int noteCount,
    required double studyScore,
  }) {
    if (extractedText.isEmpty && annotationCount == 0) {
      return 'Falta base para un analisis confiable.';
    }
    if (extractedText.isNotEmpty && annotationCount == 0) {
      return 'Hay contenido, pero falta señal humana.';
    }
    if (noteCount == 0 && annotationCount >= 3) {
      return 'Hay actividad, pero faltan notas interpretativas.';
    }
    return 'Combina contenido y señal de estudio. Score ${studyScore.toStringAsFixed(0)}/100.';
  }

  String _buildProfileLabel({
    required String extractedText,
    required int annotationCount,
    required int noteCount,
  }) {
    if (extractedText.isNotEmpty && noteCount >= 2) return 'Trabajo';
    if (extractedText.isNotEmpty && annotationCount > 0) return 'Activa';
    if (extractedText.isNotEmpty) return 'Analizable';
    if (annotationCount > 0) return 'Manual';
    return 'Basica';
  }

  String _buildReadinessLabel({
    required String extractedText,
    required int annotationCount,
  }) {
    if (extractedText.isNotEmpty && annotationCount >= 3) return 'Estudio';
    if (extractedText.isNotEmpty) return 'Resumen';
    if (annotationCount > 0) return 'Consolidar';
    return 'Preparar';
  }

  List<String> _buildStrengths({
    required Libro libro,
    required String extractedText,
    required int annotationCount,
    required int noteCount,
  }) {
    final strengths = <String>[];
    if (extractedText.isNotEmpty) {
      strengths.add('Tiene texto real del PDF.');
    }
    if (annotationCount > 0) {
      strengths.add('Ya tiene señal de lectura.');
    }
    if (noteCount >= 2) {
      strengths.add('Las notas elevan la calidad del analisis.');
    }
    if (libro.favorito) {
      strengths.add('Esta marcado como favorito.');
    }
    if (strengths.isEmpty) {
      strengths.add('Ya esta disponible para enriquecerlo.');
    }
    return strengths.take(4).toList();
  }

  List<String> _buildRisks({
    required Libro libro,
    required String extractedText,
    required int annotationCount,
  }) {
    final risks = <String>[];
    if (extractedText.isEmpty) risks.add('No hay texto extraido.');
    if (annotationCount == 0) risks.add('No hay anotaciones utiles.');
    if (libro.categoria == 'General' || libro.categoria.trim().isEmpty) {
      risks.add('La categoria actual es demasiado amplia.');
    }
    if (risks.isEmpty) risks.add('No se observan riesgos relevantes.');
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
          sourceLabel: 'analisis local',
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
              'Aun no hay base suficiente para fundamentar un criterio fuerte.',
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
          detail: 'Reescanea el PDF o valida si contiene texto seleccionable.',
          priority: 'Alta',
        ),
      );
    }
    if (annotationCount < 3) {
      actions.add(
        const AiActionItem(
          title: 'Generar señal',
          detail: 'Crea al menos 3 anotaciones en las secciones clave.',
          priority: 'Alta',
        ),
      );
    }
    if (annotationCount >= 3 && noteCount == 0) {
      actions.add(
        const AiActionItem(
          title: 'Agregar notas',
          detail: 'Añade una o dos notas interpretativas.',
          priority: 'Media',
        ),
      );
    }
    if (libro.categoria == 'General' || libro.categoria.trim().isEmpty) {
      actions.add(
        AiActionItem(
          title: 'Aplicar categoria',
          detail: 'Mover a "${_suggestCategory(libro, tags)}".',
          priority: 'Media',
        ),
      );
    }
    if (actions.isEmpty) {
      actions.add(
        const AiActionItem(
          title: 'Consolidar',
          detail: 'Exporta resumen o convierte notas en material de estudio.',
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
      prompts.add('Explica "$tag" con ejemplos de ${libro.nombre}.');
    }
    for (final anotacion in anotaciones.take(2)) {
      final text = _annotationText(anotacion);
      if (text.isEmpty) continue;
      prompts.add('¿Por que fue importante: "${_trimQuestion(text)}"?');
    }
    if (prompts.length < 4) {
      for (final sentence in _sentencesFromText(extractedText).take(2)) {
        prompts.add('Resume este fragmento: "${_trimQuestion(sentence)}"');
      }
    }
    if (prompts.isEmpty) {
      prompts.add('¿Cual es la idea central del documento?');
    }
    return prompts.take(5).toList();
  }

  List<AiRelatedBook> _buildRelatedBooks({
    required _BookContext current,
    required List<_BookContext> allContexts,
  }) {
    final related = <({AiRelatedBook item, int score})>[];
    final currentTags = current.tags.toSet();

    for (final candidate in allContexts) {
      if (candidate.libro.pdfId == current.libro.pdfId) continue;

      final overlap = currentTags.intersection(candidate.tags.toSet()).length;
      var score = overlap * 20;
      if (candidate.libro.categoria == current.libro.categoria &&
          current.libro.categoria != 'General') {
        score += 25;
      }
      if (candidate.libro.favorito == current.libro.favorito) {
        score += 5;
      }
      if (score <= 0) continue;

      related.add((
        score: score,
        item: AiRelatedBook(
          libro: candidate.libro,
          reason: overlap > 0
              ? 'Comparte ${math.min(overlap, 3)} tema(s) con este documento.'
              : 'Comparte categoria y contexto de lectura.',
          similarityScore: score.clamp(0, 100),
        ),
      ));
    }

    related.sort((a, b) => b.score.compareTo(a.score));
    return related.take(4).map((entry) => entry.item).toList();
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
        'api',
      ],
      'Negocios': [
        'negocio',
        'ventas',
        'marketing',
        'empresa',
        'finanzas',
        'liderazgo',
      ],
      'Ciencia': [
        'fisica',
        'quimica',
        'biologia',
        'investigacion',
        'cientifico',
        'laboratorio',
      ],
      'Educacion': [
        'aprendizaje',
        'didactica',
        'estudio',
        'docencia',
        'curso',
        'pedagogia',
      ],
      'Legal': [
        'ley',
        'norma',
        'contrato',
        'juridico',
        'articulo',
        'reglamento',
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
