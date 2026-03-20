import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../models/libro.dart';
import '../models/anotacion.dart';
import '../database/database_helper.dart';
import 'ai_hub_screen.dart';

class AnotacionesScreen extends StatefulWidget {
  final Libro libro;

  const AnotacionesScreen({super.key, required this.libro});

  @override
  State<AnotacionesScreen> createState() => _AnotacionesScreenState();
}

class _AnotacionesScreenState extends State<AnotacionesScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Anotacion> _anotaciones = [];
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  TipoAnotacion? _filtroTipo;
  Color? _filtroColor;
  final TextEditingController _pageFromController = TextEditingController();
  final TextEditingController _pageToController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargarAnotaciones();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _pageFromController.dispose();
    _pageToController.dispose();
    super.dispose();
  }

  Future<void> _cargarAnotaciones() async {
    setState(() => _isLoading = true);
    final anotaciones =
        await _dbHelper.obtenerTodasAnotaciones(widget.libro.pdfId);
    setState(() {
      _anotaciones = anotaciones;
      _isLoading = false;
    });
  }

  Future<void> _exportarAnotaciones() async {
    final formato = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.description),
              title: const Text('Exportar TXT'),
              onTap: () => Navigator.pop(context, 'txt'),
            ),
            ListTile(
              leading: const Icon(Icons.code),
              title: const Text('Exportar Markdown'),
              onTap: () => Navigator.pop(context, 'md'),
            ),
            ListTile(
              leading: const Icon(Icons.table_chart),
              title: const Text('Exportar CSV'),
              onTap: () => Navigator.pop(context, 'csv'),
            ),
          ],
        ),
      ),
    );
    if (formato == null) return;

    final data = _anotacionesFiltradas;
    if (data.isEmpty) return;

    String exportText;
    switch (formato) {
      case 'md':
        exportText = _buildMarkdown(data);
        break;
      case 'csv':
        exportText = _buildCsv(data);
        break;
      default:
        exportText = _buildTxt(data);
    }

    await Share.share(exportText,
        subject: 'Anotaciones de ${widget.libro.nombre}');
  }

  List<Anotacion> get _anotacionesFiltradas {
    final query = _searchQuery.trim().toLowerCase();
    final pageFrom = int.tryParse(_pageFromController.text.trim());
    final pageTo = int.tryParse(_pageToController.text.trim());
    return _anotaciones.where((anotacion) {
      final cumpleTipo = _filtroTipo == null || anotacion.tipo == _filtroTipo;
      if (!cumpleTipo) return false;
      final cumpleColor =
          _filtroColor == null || anotacion.color == _filtroColor;
      if (!cumpleColor) return false;
      final cumpleDesde = pageFrom == null || anotacion.pagina >= pageFrom;
      final cumpleHasta = pageTo == null || anotacion.pagina <= pageTo;
      if (!cumpleDesde || !cumpleHasta) return false;
      if (query.isEmpty) return true;
      final texto = (anotacion.textoSeleccionado ?? '').toLowerCase();
      final nota = (anotacion.contenidoNota ?? '').toLowerCase();
      return texto.contains(query) || nota.contains(query);
    }).toList();
  }

  String _tipoLabel(TipoAnotacion tipo) {
    switch (tipo) {
      case TipoAnotacion.highlight:
        return 'RESALTADO';
      case TipoAnotacion.underline:
        return 'SUBRAYADO';
      case TipoAnotacion.note:
        return 'NOTA';
      default:
        return tipo.name.toUpperCase();
    }
  }

  String _buildTxt(List<Anotacion> data) {
    final buffer = StringBuffer('ANOTACIONES DE: ${widget.libro.nombre}\n\n');
    for (final anotacion in data) {
      buffer.writeln(
          '[P${anotacion.pagina}] ${_tipoLabel(anotacion.tipo)} - ${anotacion.contenidoNota ?? anotacion.textoSeleccionado ?? ''}');
    }
    return buffer.toString();
  }

  String _buildMarkdown(List<Anotacion> data) {
    final buffer = StringBuffer('# Anotaciones - ${widget.libro.nombre}\n\n');
    for (final anotacion in data) {
      buffer.writeln(
          '- **P${anotacion.pagina}** `${_tipoLabel(anotacion.tipo)}` ${anotacion.contenidoNota ?? anotacion.textoSeleccionado ?? ''}');
    }
    return buffer.toString();
  }

  String _buildCsv(List<Anotacion> data) {
    final buffer = StringBuffer('pagina,tipo,color,texto\n');
    for (final a in data) {
      final text = (a.contenidoNota ?? a.textoSeleccionado ?? '')
          .replaceAll('"', '""')
          .replaceAll('\n', ' ');
      buffer.writeln(
          '${a.pagina},${_tipoLabel(a.tipo)},${a.color.toARGB32()},"$text"');
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Anotaciones - ${widget.libro.nombre}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_awesome),
            tooltip: 'Analizar con IA',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AiHubScreen(initialBook: widget.libro),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: _anotaciones.isEmpty ? null : _exportarAnotaciones,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _anotaciones.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.note_alt_outlined,
                          size: 72,
                          color: Theme.of(context).colorScheme.outline),
                      const SizedBox(height: 16),
                      const Text(
                        'No hay anotaciones',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Resalta texto o agrega notas mientras lees',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                        decoration: InputDecoration(
                          hintText: 'Buscar en anotaciones...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                  icon: const Icon(Icons.clear),
                                )
                              : null,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Todas'),
                            selected: _filtroTipo == null,
                            onSelected: (_) =>
                                setState(() => _filtroTipo = null),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Resaltados'),
                            selected: _filtroTipo == TipoAnotacion.highlight,
                            onSelected: (_) => setState(
                                () => _filtroTipo = TipoAnotacion.highlight),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Subrayados'),
                            selected: _filtroTipo == TipoAnotacion.underline,
                            onSelected: (_) => setState(
                                () => _filtroTipo = TipoAnotacion.underline),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Notas'),
                            selected: _filtroTipo == TipoAnotacion.note,
                            onSelected: (_) => setState(
                                () => _filtroTipo = TipoAnotacion.note),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Color'),
                            selected: _filtroColor != null,
                            onSelected: (_) async {
                              if (_filtroColor != null) {
                                setState(() => _filtroColor = null);
                                return;
                              }
                              final color = await showDialog<Color>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: const Text('Filtrar por color'),
                                  content: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      Colors.yellow,
                                      Colors.green,
                                      Colors.blue,
                                      Colors.red,
                                      Colors.purple,
                                      Colors.orange,
                                    ]
                                        .map(
                                          (c) => GestureDetector(
                                            onTap: () =>
                                                Navigator.pop(dialogContext, c),
                                            child: CircleAvatar(
                                              backgroundColor: c,
                                              radius: 16,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),
                              );
                              if (color != null) {
                                setState(() => _filtroColor = color);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 90,
                            child: TextField(
                              controller: _pageFromController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Pág. desde',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 90,
                            child: TextField(
                              controller: _pageToController,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Pág. hasta',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${_anotacionesFiltradas.length} resultado(s)',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: _anotacionesFiltradas.isEmpty
                          ? const Center(
                              child: Text('No hay resultados con ese filtro'),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: _anotacionesFiltradas.length,
                              itemBuilder: (context, index) {
                                final anotacion = _anotacionesFiltradas[index];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  child: ListTile(
                                    leading: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: anotacion.color
                                            .withValues(alpha: 0.3),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Icon(
                                        anotacion.tipo == TipoAnotacion.note
                                            ? Icons.note
                                            : Icons.highlight,
                                        color: anotacion.color,
                                      ),
                                    ),
                                    title: Text(
                                      anotacion.tipo == TipoAnotacion.note
                                          ? anotacion.contenidoNota ?? 'Nota'
                                          : (anotacion.textoSeleccionado
                                                      ?.trim()
                                                      .isNotEmpty ==
                                                  true)
                                              ? anotacion.textoSeleccionado!
                                                  .trim()
                                              : 'Resaltado',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('Página ${anotacion.pagina}'),
                                        if (anotacion.tipo !=
                                                TipoAnotacion.note &&
                                            anotacion.textoSeleccionado !=
                                                null &&
                                            anotacion.textoSeleccionado!
                                                .trim()
                                                .isNotEmpty)
                                          Text(
                                            'Texto: "${anotacion.textoSeleccionado!.trim()}"',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[600],
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        if (anotacion.tipo ==
                                                TipoAnotacion.note &&
                                            anotacion.textoSeleccionado != null)
                                          Text(
                                            'Sobre: "${anotacion.textoSeleccionado}"',
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey[600]),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                      ],
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete,
                                          color: Colors.red),
                                      onPressed: () async {
                                        final confirm = await showDialog<bool>(
                                          context: context,
                                          builder: (dialogContext) =>
                                              AlertDialog(
                                            title: const Text(
                                                'Eliminar anotación'),
                                            content: const Text(
                                                'Esta acción no se puede deshacer.'),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(
                                                    dialogContext, false),
                                                child: const Text('Cancelar'),
                                              ),
                                              FilledButton(
                                                onPressed: () => Navigator.pop(
                                                    dialogContext, true),
                                                child: const Text('Eliminar'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirm == true) {
                                          await _dbHelper
                                              .eliminarAnotacion(anotacion.id!);
                                          await _cargarAnotaciones();
                                        }
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
    );
  }
}
