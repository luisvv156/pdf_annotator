import 'package:flutter/material.dart';

import '../database/database_helper.dart';
import '../models/ai_insights.dart';
import '../models/libro.dart';
import '../services/ai_insights_service.dart';

enum _AiSection { resumen, evidencia, acciones }

class AiHubScreen extends StatefulWidget {
  final Libro? initialBook;

  const AiHubScreen({super.key, this.initialBook});

  @override
  State<AiHubScreen> createState() => _AiHubScreenState();
}

class _AiHubScreenState extends State<AiHubScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final AiInsightsService _aiService = AiInsightsService();

  bool _loading = true;
  bool _saving = false;
  List<Libro> _books = [];
  Libro? _selectedBook;
  AiLibraryInsight? _libraryInsight;
  AiBookInsight? _bookInsight;
  _AiSection _section = _AiSection.resumen;

  @override
  void initState() {
    super.initState();
    _selectedBook = widget.initialBook;
    _loadInsights();
  }

  Future<void> _loadInsights({String? preferredPdfId}) async {
    setState(() => _loading = true);

    final books = await _dbHelper.obtenerLibros();
    Libro? selected;
    final targetPdfId =
        preferredPdfId ?? _selectedBook?.pdfId ?? widget.initialBook?.pdfId;

    if (targetPdfId != null) {
      for (final book in books) {
        if (book.pdfId == targetPdfId) {
          selected = book;
          break;
        }
      }
    }
    selected ??= books.isNotEmpty ? books.first : null;

    final libraryInsight = await _aiService.buildLibraryInsight();
    final bookInsight =
        selected != null ? await _aiService.buildBookInsight(selected) : null;

    if (!mounted) return;
    setState(() {
      _books = books;
      _selectedBook = selected;
      _libraryInsight = libraryInsight;
      _bookInsight = bookInsight;
      _loading = false;
    });
  }

  Future<void> _selectBook(Libro? libro) async {
    if (libro == null) return;
    setState(() {
      _selectedBook = libro;
      _loading = true;
    });
    final insight = await _aiService.buildBookInsight(libro);
    if (!mounted) return;
    setState(() {
      _bookInsight = insight;
      _loading = false;
      _section = _AiSection.resumen;
    });
  }

  Future<void> _jumpDocument(int offset) async {
    if (_selectedBook == null || _books.isEmpty) return;
    final currentIndex =
        _books.indexWhere((book) => book.pdfId == _selectedBook!.pdfId);
    if (currentIndex < 0) return;
    final nextIndex = currentIndex + offset;
    if (nextIndex < 0 || nextIndex >= _books.length) return;
    await _selectBook(_books[nextIndex]);
  }

  void _changeSection(int offset) {
    final values = _AiSection.values;
    final currentIndex = values.indexOf(_section);
    final nextIndex = currentIndex + offset;
    if (nextIndex < 0 || nextIndex >= values.length) return;
    setState(() => _section = values[nextIndex]);
  }

  void _handleHorizontalSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 180) return;
    if (velocity < 0) {
      _changeSection(1);
    } else {
      _changeSection(-1);
    }
  }

  Future<void> _saveCurrentAnalysis() async {
    final insight = _bookInsight;
    if (insight == null) return;

    setState(() => _saving = true);
    await _dbHelper.guardarAnalisisAiLibro(
      insight.libro.pdfId,
      {
        'ai_headline': insight.headline,
        'ai_overview': insight.overview,
        'ai_diagnosis': insight.diagnosis,
        'ai_tags': insight.tags,
        'ai_strengths': insight.strengths,
        'ai_risks': insight.risks,
        'ai_prompts': insight.studyPrompts,
        'ai_suggested_category': insight.suggestedCategory,
        'ai_profile_label': insight.profileLabel,
        'ai_readiness_label': insight.readinessLabel,
        'ai_study_score': insight.studyScore,
        'ai_confidence_score': insight.confidenceScore,
        'ai_cached_at': DateTime.now().toIso8601String(),
      },
    );
    if (!mounted) return;
    await _loadInsights(preferredPdfId: insight.libro.pdfId);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Analisis IA guardado.')),
    );
  }

  Future<void> _applySuggestedCategory() async {
    final insight = _bookInsight;
    if (insight == null) return;

    setState(() => _saving = true);
    await _dbHelper.actualizarCategoriaLibro(
      insight.libro.pdfId,
      insight.suggestedCategory,
    );
    await _dbHelper.guardarAnalisisAiLibro(
      insight.libro.pdfId,
      {
        'ai_suggested_category': insight.suggestedCategory,
        'ai_category_applied_at': DateTime.now().toIso8601String(),
      },
    );
    if (!mounted) return;
    await _loadInsights(preferredPdfId: insight.libro.pdfId);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Categoria: ${insight.suggestedCategory}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asistente IA'),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          IconButton(
            onPressed: _saving ? null : _loadInsights,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadInsights,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  if (_libraryInsight != null) _buildLibrarySummary(context),
                  const SizedBox(height: 16),
                  if (_books.isEmpty)
                    _card(
                      context,
                      child: const Text(
                        'Agrega PDFs para activar el asistente.',
                      ),
                    )
                  else ...[
                    _buildDocumentToolbar(context),
                    const SizedBox(height: 12),
                    if (_bookInsight != null) ...[
                      _buildDocumentHeader(context, _bookInsight!),
                      const SizedBox(height: 12),
                      _buildSectionSwitcher(context),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onHorizontalDragEnd: _handleHorizontalSwipe,
                        child: _buildSectionCard(context, _bookInsight!),
                      ),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildLibrarySummary(BuildContext context) {
    final insight = _libraryInsight!;
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _statusChip(context, insight.engineLabel),
              const SizedBox(width: 8),
              _statusChip(context, insight.maturityLabel),
              const Spacer(),
              Text(
                '${insight.indexedBooks}/${insight.totalBooks} indexados',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            insight.headline,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            insight.overview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _miniMetric(context, 'PDFs', insight.totalBooks.toString()),
              _miniMetric(
                  context, 'Anotados', insight.annotatedBooks.toString()),
              _miniMetric(context, 'Notas', insight.totalNotes.toString()),
              _miniMetric(
                context,
                'Temas',
                insight.topTopics.isEmpty
                    ? '0'
                    : insight.topTopics.length.toString(),
              ),
            ],
          ),
          if (insight.smartCollections.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: insight.smartCollections
                  .take(4)
                  .map(
                    (item) =>
                        _topicChip(context, '${item.title}: ${item.count}'),
                  )
                  .toList(),
            ),
          ],
          if (insight.recommendations.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Sugerido: ${insight.recommendations.first.libro.nombre}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDocumentToolbar(BuildContext context) {
    final currentIndex = _selectedBook == null
        ? -1
        : _books.indexWhere((book) => book.pdfId == _selectedBook!.pdfId);
    final hasPrev = currentIndex > 0;
    final hasNext = currentIndex >= 0 && currentIndex < _books.length - 1;

    return _card(
      context,
      child: Column(
        children: [
          DropdownButtonFormField<Libro>(
            value: _selectedBook,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Documento',
              prefixIcon: Icon(Icons.find_in_page_outlined),
            ),
            items: _books.map((book) {
              return DropdownMenuItem<Libro>(
                value: book,
                child: Text(
                  book.nombre,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: _selectBook,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: hasPrev ? () => _jumpDocument(-1) : null,
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Anterior'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: hasNext ? () => _jumpDocument(1) : null,
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('Siguiente'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentHeader(BuildContext context, AiBookInsight insight) {
    final cachedAt = insight.libro.metadata?['ai_cached_at']?.toString();
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _statusChip(context, insight.engineLabel),
              _statusChip(context, insight.profileLabel),
              _statusChip(context, insight.readinessLabel),
              _statusChip(context, insight.suggestedCategory),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            insight.headline,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            _shorten(insight.overview, 120),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _miniMetric(
                context,
                'Confianza',
                '${insight.confidenceScore.toStringAsFixed(0)}%',
              ),
              _miniMetric(
                context,
                'Score',
                insight.studyScore.toStringAsFixed(0),
              ),
              _miniMetric(
                context,
                'Texto',
                _compactNumber(insight.extractedCharacters),
              ),
              _miniMetric(
                context,
                'Anot.',
                insight.annotationCount.toString(),
              ),
            ],
          ),
          if (cachedAt != null && cachedAt.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Guardado: ${_formatDate(cachedAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _saving ? null : _saveCurrentAnalysis,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Guardar'),
              ),
              OutlinedButton.icon(
                onPressed: _saving ? null : _applySuggestedCategory,
                icon: const Icon(Icons.category_outlined),
                label: const Text('Aplicar categoria'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionSwitcher(BuildContext context) {
    return SegmentedButton<_AiSection>(
      segments: const [
        ButtonSegment(
          value: _AiSection.resumen,
          icon: Icon(Icons.dashboard_outlined),
          label: Text('Resumen'),
        ),
        ButtonSegment(
          value: _AiSection.evidencia,
          icon: Icon(Icons.fact_check_outlined),
          label: Text('Evidencia'),
        ),
        ButtonSegment(
          value: _AiSection.acciones,
          icon: Icon(Icons.task_alt_outlined),
          label: Text('Acciones'),
        ),
      ],
      selected: {_section},
      onSelectionChanged: (selection) {
        setState(() => _section = selection.first);
      },
    );
  }

  Widget _buildSectionCard(BuildContext context, AiBookInsight insight) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: _card(
        context,
        key: ValueKey(_section),
        child: switch (_section) {
          _AiSection.resumen => _buildSummarySection(context, insight),
          _AiSection.evidencia => _buildEvidenceSection(context, insight),
          _AiSection.acciones => _buildActionsSection(context, insight),
        },
      ),
    );
  }

  Widget _buildSummarySection(BuildContext context, AiBookInsight insight) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, 'Resumen'),
        const SizedBox(height: 10),
        Text(
          _shorten(insight.diagnosis, 140),
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.4),
        ),
        const SizedBox(height: 16),
        if (insight.tags.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: insight.tags
                .take(4)
                .map((tag) => _topicChip(context, tag))
                .toList(),
          ),
        if (insight.tags.isNotEmpty) const SizedBox(height: 16),
        _listBlock(context, 'Fortalezas', insight.strengths.take(3).toList()),
        const SizedBox(height: 12),
        _listBlock(context, 'Riesgos', insight.risks.take(3).toList()),
        if (insight.relatedBooks.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Relacionados',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          ...insight.relatedBooks.take(3).map((item) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () => _selectBook(item.libro),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.libro.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _shorten(item.reason, 70),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${item.similarityScore}%'),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildEvidenceSection(BuildContext context, AiBookInsight insight) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, 'Evidencia'),
        const SizedBox(height: 10),
        ...insight.evidence.take(3).map((item) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color:
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                Text(_shorten(item.snippet, 160)),
                const SizedBox(height: 6),
                Text(
                  item.sourceLabel,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          );
        }),
        Text(
          'Desliza horizontalmente para cambiar de seccion.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildActionsSection(BuildContext context, AiBookInsight insight) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, 'Acciones'),
        const SizedBox(height: 10),
        ...insight.actionPlan.take(3).map((item) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _priorityColor(item.priority).withValues(alpha: 0.25),
              ),
              color: _priorityColor(item.priority).withValues(alpha: 0.06),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _priorityBadge(context, item.priority),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(_shorten(item.detail, 120)),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 8),
        _listBlock(
          context,
          'Prompts',
          insight.studyPrompts.take(3).map((e) => _shorten(e, 90)).toList(),
        ),
      ],
    );
  }

  Widget _card(
    BuildContext context, {
    required Widget child,
    Key? key,
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
  }) {
    return Container(
      key: key,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
    );
  }

  Widget _listBlock(BuildContext context, String title, List<String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        ...items.map((item) => _bulletLine(context, item)),
      ],
    );
  }

  Widget _bulletLine(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.only(top: 7),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _shorten(text, 110),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(BuildContext context, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }

  Widget _topicChip(BuildContext context, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }

  Widget _miniMetric(BuildContext context, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 2),
          Text(label),
        ],
      ),
    );
  }

  Widget _priorityBadge(BuildContext context, String label) {
    final color = _priorityColor(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }

  Color _priorityColor(String priority) {
    return switch (priority) {
      'Alta' => const Color(0xFFBE123C),
      'Media' => const Color(0xFFB45309),
      _ => const Color(0xFF0F766E),
    };
  }

  String _shorten(String text, int maxLength) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= maxLength) return compact;
    return '${compact.substring(0, maxLength - 3)}...';
  }

  String _compactNumber(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}k';
    }
    return '$value';
  }

  String _formatDate(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return value;
    final local = parsed.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }
}
