import 'dart:convert';
import 'dart:io';

import '../models/ai_insights.dart';
import '../models/anotacion.dart';
import '../models/libro.dart';
import 'ai_backend_config.dart';

class AiRemoteBookInsightPatch {
  final String? headline;
  final String? overview;
  final String? diagnosis;
  final String? suggestedCategory;
  final String? profileLabel;
  final String? readinessLabel;
  final double? confidenceScore;
  final double? studyScore;
  final List<String>? tags;
  final List<String>? strengths;
  final List<String>? risks;
  final List<AiEvidenceItem>? evidence;
  final List<AiActionItem>? actionPlan;
  final List<String>? studyPrompts;

  const AiRemoteBookInsightPatch({
    this.headline,
    this.overview,
    this.diagnosis,
    this.suggestedCategory,
    this.profileLabel,
    this.readinessLabel,
    this.confidenceScore,
    this.studyScore,
    this.tags,
    this.strengths,
    this.risks,
    this.evidence,
    this.actionPlan,
    this.studyPrompts,
  });

  factory AiRemoteBookInsightPatch.fromJson(Map<String, dynamic> json) {
    return AiRemoteBookInsightPatch(
      headline: _stringOrNull(json['headline']),
      overview: _stringOrNull(json['overview']),
      diagnosis: _stringOrNull(json['diagnosis']),
      suggestedCategory: _stringOrNull(json['suggestedCategory']),
      profileLabel: _stringOrNull(json['profileLabel']),
      readinessLabel: _stringOrNull(json['readinessLabel']),
      confidenceScore: _doubleOrNull(json['confidenceScore']),
      studyScore: _doubleOrNull(json['studyScore']),
      tags: _stringList(json['tags']),
      strengths: _stringList(json['strengths']),
      risks: _stringList(json['risks']),
      evidence: _evidenceList(json['evidence']),
      actionPlan: _actionList(json['actionPlan']),
      studyPrompts: _stringList(json['studyPrompts']),
    );
  }

  static String? _stringOrNull(dynamic value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }

  static double? _doubleOrNull(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static List<String>? _stringList(dynamic value) {
    if (value is! List) return null;
    final items = value
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toList();
    return items.isEmpty ? null : items;
  }

  static List<AiEvidenceItem>? _evidenceList(dynamic value) {
    if (value is! List) return null;
    final items = <AiEvidenceItem>[];
    for (final item in value) {
      if (item is! Map) continue;
      final title = _stringOrNull(item['title']);
      final snippet = _stringOrNull(item['snippet']);
      final sourceLabel = _stringOrNull(item['sourceLabel']);
      if (title == null || snippet == null || sourceLabel == null) continue;
      items.add(
        AiEvidenceItem(
          title: title,
          snippet: snippet,
          sourceLabel: sourceLabel,
        ),
      );
    }
    return items.isEmpty ? null : items;
  }

  static List<AiActionItem>? _actionList(dynamic value) {
    if (value is! List) return null;
    final items = <AiActionItem>[];
    for (final item in value) {
      if (item is! Map) continue;
      final title = _stringOrNull(item['title']);
      final detail = _stringOrNull(item['detail']);
      final priority = _stringOrNull(item['priority']);
      if (title == null || detail == null || priority == null) continue;
      items.add(
        AiActionItem(
          title: title,
          detail: detail,
          priority: priority,
        ),
      );
    }
    return items.isEmpty ? null : items;
  }
}

class AiRemoteService {
  const AiRemoteService();

  bool get isConfigured => AiBackendConfig.isConfigured;

  Future<AiRemoteBookInsightPatch?> generateBookInsight({
    required Libro libro,
    required String extractedText,
    required List<Anotacion> anotaciones,
  }) async {
    if (!isConfigured) return null;

    final client = HttpClient();
    try {
      final baseUri = Uri.parse(AiBackendConfig.baseUrl);
      final uri = baseUri.resolve(AiBackendConfig.bookInsightPath);
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.add(
        utf8.encode(
          jsonEncode({
            'book': {
              'pdfId': libro.pdfId,
              'title': libro.nombre,
              'category': libro.categoria,
              'currentPage': libro.paginaActual,
              'totalPages': libro.totalPaginas,
              'isFavorite': libro.favorito,
            },
            'extractedText': extractedText,
            'annotations': anotaciones
                .map(
                  (item) => {
                    'page': item.pagina,
                    'type': item.tipo.name,
                    'selectedText': item.textoSeleccionado,
                    'note': item.contenidoNota,
                  },
                )
                .toList(),
          }),
        ),
      );

      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      return AiRemoteBookInsightPatch.fromJson(decoded);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
