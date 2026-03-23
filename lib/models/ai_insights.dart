import 'libro.dart';

class AiCategoryInsight {
  final String name;
  final int count;

  const AiCategoryInsight({
    required this.name,
    required this.count,
  });
}

class AiEvidenceItem {
  final String title;
  final String snippet;
  final String sourceLabel;

  const AiEvidenceItem({
    required this.title,
    required this.snippet,
    required this.sourceLabel,
  });
}

class AiActionItem {
  final String title;
  final String detail;
  final String priority;

  const AiActionItem({
    required this.title,
    required this.detail,
    required this.priority,
  });
}

class AiRecommendation {
  final Libro libro;
  final String reason;
  final String status;
  final List<String> tags;

  const AiRecommendation({
    required this.libro,
    required this.reason,
    required this.status,
    required this.tags,
  });
}

class AiRelatedBook {
  final Libro libro;
  final String reason;
  final int similarityScore;

  const AiRelatedBook({
    required this.libro,
    required this.reason,
    required this.similarityScore,
  });
}

class AiSmartCollection {
  final String title;
  final String description;
  final int count;

  const AiSmartCollection({
    required this.title,
    required this.description,
    required this.count,
  });
}

class AiBookInsight {
  final Libro libro;
  final String engineLabel;
  final String headline;
  final String overview;
  final String diagnosis;
  final String suggestedCategory;
  final String profileLabel;
  final String readinessLabel;
  final double confidenceScore;
  final double studyScore;
  final double extractionCoverage;
  final int extractedCharacters;
  final int indexedPageCount;
  final int annotationCount;
  final int noteCount;
  final int highlightCount;
  final int underlineCount;
  final List<String> tags;
  final List<String> strengths;
  final List<String> risks;
  final List<AiEvidenceItem> evidence;
  final List<AiActionItem> actionPlan;
  final List<String> studyPrompts;
  final List<AiRelatedBook> relatedBooks;

  const AiBookInsight({
    required this.libro,
    required this.engineLabel,
    required this.headline,
    required this.overview,
    required this.diagnosis,
    required this.suggestedCategory,
    required this.profileLabel,
    required this.readinessLabel,
    required this.confidenceScore,
    required this.studyScore,
    required this.extractionCoverage,
    required this.extractedCharacters,
    required this.indexedPageCount,
    required this.annotationCount,
    required this.noteCount,
    required this.highlightCount,
    required this.underlineCount,
    required this.tags,
    required this.strengths,
    required this.risks,
    required this.evidence,
    required this.actionPlan,
    required this.studyPrompts,
    required this.relatedBooks,
  });
}

class AiLibraryInsight {
  final String engineLabel;
  final String headline;
  final String overview;
  final String maturityLabel;
  final int totalBooks;
  final int favoriteBooks;
  final int annotatedBooks;
  final int indexedBooks;
  final int totalAnnotations;
  final int totalNotes;
  final int totalIndexedCharacters;
  final List<String> topTopics;
  final List<String> strengths;
  final List<String> risks;
  final List<String> focusAreas;
  final List<AiCategoryInsight> categories;
  final List<AiRecommendation> recommendations;
  final List<AiSmartCollection> smartCollections;

  const AiLibraryInsight({
    required this.engineLabel,
    required this.headline,
    required this.overview,
    required this.maturityLabel,
    required this.totalBooks,
    required this.favoriteBooks,
    required this.annotatedBooks,
    required this.indexedBooks,
    required this.totalAnnotations,
    required this.totalNotes,
    required this.totalIndexedCharacters,
    required this.topTopics,
    required this.strengths,
    required this.risks,
    required this.focusAreas,
    required this.categories,
    required this.recommendations,
    required this.smartCollections,
  });
}
