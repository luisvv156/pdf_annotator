import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/libro.dart';
import '../database/database_helper.dart';
import '../services/pdf_scanner_service.dart';
import 'ai_hub_screen.dart';
import 'lector_screen.dart';
import 'anotaciones_screen.dart';
import 'colecciones_screen.dart';
import 'settings_screen.dart';
import '../widgets/grid_item.dart';
import '../utils/constants.dart';

class BibliotecaScreen extends StatefulWidget {
  const BibliotecaScreen({super.key});

  @override
  State<BibliotecaScreen> createState() => _BibliotecaScreenState();
}

class _BibliotecaScreenState extends State<BibliotecaScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final PdfScannerService _scannerService = PdfScannerService();

  List<Libro> _libros = [];
  bool _isLoading = true;
  String _viewMode = AppConstants.viewModeGrid;
  String _searchQuery = '';
  String _scanStatus = '';
  bool _isGeneratingCovers = false;
  bool _isGeneratingTextIndex = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargarPreferencias();
    _cargarLibros();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _cargarPreferencias() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _viewMode = prefs.getString(AppConstants.prefViewMode) ??
          AppConstants.viewModeGrid;
    });
  }

  Future<void> _guardarPreferencias() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.prefViewMode, _viewMode);
  }

  Future<void> _cargarLibros() async {
    setState(() {
      _isLoading = true;
      _scanStatus = 'Cargando biblioteca...';
    });
    try {
      final libros = await _dbHelper.obtenerLibros();
      setState(() {
        _libros = libros;
        _isLoading = false;
      });

      if (!_isGeneratingCovers &&
          libros.any((libro) => libro.portada == null)) {
        unawaited(_generarPortadasPendientesEnSegundoPlano());
      }

      if (!_isGeneratingTextIndex) {
        unawaited(_generarIndicesTextoPendientesEnSegundoPlano());
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _generarPortadasPendientesEnSegundoPlano() async {
    if (_isGeneratingCovers || !mounted) return;
    _isGeneratingCovers = true;

    try {
      final generadas = await _scannerService.generarPortadasPendientes(
        limit: 12,
      );

      if (!mounted) return;
      if (generadas > 0) {
        await _refrescarLibrosSilencioso();
      }
    } finally {
      _isGeneratingCovers = false;
    }
  }

  Future<void> _refrescarLibrosSilencioso() async {
    try {
      final libros = await _dbHelper.obtenerLibros();
      if (!mounted) return;
      setState(() {
        _libros = libros;
      });
    } catch (_) {
      // Ignorar errores de refresco silencioso.
    }
  }

  Future<void> _generarIndicesTextoPendientesEnSegundoPlano() async {
    if (_isGeneratingTextIndex || !mounted) return;
    _isGeneratingTextIndex = true;

    try {
      final generados = await _scannerService.generarIndicesTextoPendientes(
        limit: 8,
      );

      if (!mounted) return;
      if (generados > 0) {
        await _refrescarLibrosSilencioso();
      }
    } finally {
      _isGeneratingTextIndex = false;
    }
  }

  Future<void> _agregarPdf() async {
    try {
      const XTypeGroup typeGroup = XTypeGroup(
        label: 'PDF',
        extensions: ['pdf'],
      );

      final files = await openFiles(acceptedTypeGroups: [typeGroup]);

      if (files.isNotEmpty) {
        setState(() {
          _isLoading = true;
          _scanStatus = 'Agregando archivos seleccionados...';
        });

        for (var file in files) {
          await _scannerService.agregarPdfManual(file.path);
        }

        await _cargarLibros();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('PDFs agregados correctamente')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _escanearDispositivo() async {
    setState(() {
      _isLoading = true;
      _scanStatus = 'Preparando escaneo...';
    });
    try {
      final permisos = await _scannerService.solicitarPermisos();
      if (!permisos) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Se requieren permisos de almacenamiento')),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      final resultado = await _scannerService.escanearCarpetasComunes(
        onProgress: (progress) {
          if (!mounted) return;
          final currentName = progress.currentPath?.split('/').last ?? '';
          setState(() {
            _scanStatus =
                'Escaneando... PDFs: ${progress.foundPdfs} | nuevos: ${progress.added}'
                '${currentName.isNotEmpty ? '\n$currentName' : ''}';
          });
        },
      );

      await _cargarLibros();

      if (mounted) {
        final parts = <String>[
          'Escaneo completado',
          '${resultado.foundPdfs} PDFs detectados',
          '${resultado.added} nuevos',
        ];
        if (resultado.existing > 0) {
          parts.add('${resultado.existing} existentes');
        }
        if (resultado.removedMissing > 0) {
          parts.add('${resultado.removedMissing} eliminados');
        }
        if (resultado.failed > 0) {
          parts.add('${resultado.failed} con error');
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(parts.join(' • '))),
        );
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  void _abrirPdf(Libro libro) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LectorScreen(libro: libro),
      ),
    );

    if (result == true) {
      _cargarLibros();
    }
  }

  Future<void> _toggleFavorito(Libro libro) async {
    await _dbHelper.actualizarFavoritoLibro(libro.pdfId, !libro.favorito);
    await _cargarLibros();
  }

  void _openColecciones() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const ColeccionesScreen(),
      ),
    );
    _cargarLibros();
  }

  void _toggleViewMode() {
    setState(() {
      _viewMode = _viewMode == AppConstants.viewModeGrid
          ? AppConstants.viewModeList
          : AppConstants.viewModeGrid;
    });
    _guardarPreferencias();
  }

  void _openAiHub() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AiHubScreen(),
      ),
    );
  }

  List<Libro> get _librosFiltrados {
    if (_searchQuery.isEmpty) return _libros;
    return _libros
        .where((libro) =>
            libro.nombre.toLowerCase().contains(_searchQuery.toLowerCase()))
        .toList();
  }

  Future<void> _mostrarEstadisticas() async {
    final stats = await _dbHelper.obtenerEstadisticas();

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Estadísticas'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatRow('📚 Libros:', stats['totalLibros'].toString()),
            const Divider(),
            _buildStatRow(
                '✏️ Anotaciones:', stats['totalAnotaciones'].toString()),
            _buildStatRow(
                '🔖 Marcadores:', stats['totalMarcadores'].toString()),
            const Divider(),
            _buildStatRow(
                '📄 Páginas leídas:', stats['totalPaginasLeidas'].toString()),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(value,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Biblioteca'),
            Text(
              '${_libros.length} documentos',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Buscar PDFs...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_awesome),
            onPressed: _openAiHub,
            tooltip: 'Asistente IA',
          ),
          IconButton(
            icon: const Icon(Icons.tune),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
            tooltip: 'Ajustes',
          ),
          IconButton(
            icon: const Icon(Icons.folder),
            onPressed: _openColecciones,
            tooltip: 'Colecciones',
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart),
            onPressed: _mostrarEstadisticas,
            tooltip: 'Estadísticas',
          ),
          IconButton(
            icon: Icon(_viewMode == AppConstants.viewModeGrid
                ? Icons.view_list
                : Icons.grid_view),
            onPressed: _toggleViewMode,
            tooltip: _viewMode == AppConstants.viewModeGrid
                ? 'Vista lista'
                : 'Vista cuadrícula',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _escanearDispositivo,
            tooltip: 'Escanear dispositivo',
          ),
        ],
      ),
      body: _isLoading
          ? _buildLoadingState()
          : _librosFiltrados.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _cargarLibros,
                  child: _buildBiblioteca(),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _agregarPdf,
        icon: const Icon(Icons.add),
        label: const Text('Agregar PDF'),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.picture_as_pdf, size: 120, color: Colors.grey[400]),
            const SizedBox(height: 24),
            Text(
              'No hay PDFs',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No se encontraron resultados para "$_searchQuery"'
                  : 'Agrega PDFs para comenzar a leer y anotar',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (_searchQuery.isNotEmpty)
              ElevatedButton.icon(
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                icon: const Icon(Icons.clear),
                label: const Text('Limpiar búsqueda'),
              )
            else
              Column(
                children: [
                  ElevatedButton.icon(
                    onPressed: _agregarPdf,
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar PDF manualmente'),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: _escanearDispositivo,
                    icon: const Icon(Icons.search),
                    label: const Text('Escanear dispositivo'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              _scanStatus.isEmpty ? 'Cargando biblioteca...' : _scanStatus,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBiblioteca() {
    if (_viewMode == AppConstants.viewModeGrid) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final crossAxisCount = width >= 1200
              ? 6
              : width >= 992
                  ? 5
                  : width >= 768
                      ? 4
                      : width >= 520
                          ? 3
                          : 2;
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              childAspectRatio: 0.72,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: _librosFiltrados.length,
            itemBuilder: (context, index) {
              final libro = _librosFiltrados[index];
              return GridItem(
                libro: libro,
                onTap: () => _abrirPdf(libro),
                onLongPress: () => _mostrarOpcionesLibro(libro),
                onFavorite: () => _toggleFavorito(libro),
              );
            },
          );
        },
      );
    } else {
      return ListView.builder(
        padding: const EdgeInsets.all(8),
        itemCount: _librosFiltrados.length,
        itemBuilder: (context, index) {
          return _buildListItem(_librosFiltrados[index]);
        },
      );
    }
  }

  Widget _buildListItem(Libro libro) {
    final progress = libro.totalPaginas > 0
        ? (libro.paginaActual / libro.totalPaginas).clamp(0, 1).toDouble()
        : 0.0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ListTile(
        leading: Container(
          width: 50,
          height: 65,
          decoration: BoxDecoration(
            color: Colors.grey[300],
            borderRadius: BorderRadius.circular(8),
          ),
          child: libro.portada != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    libro.portada!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.picture_as_pdf, size: 30),
                  ),
                )
              : const Icon(Icons.picture_as_pdf, size: 30),
        ),
        title: Text(
          libro.nombre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${libro.totalPaginas} páginas • ${libro.tamanoFormateado}'),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
              ),
            ),
            if (libro.ultimaLectura != null)
              Text(
                'Leído: ${_formatearFecha(libro.ultimaLectura!)}',
                style: TextStyle(fontSize: 11, color: Colors.grey[500]),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                libro.favorito ? Icons.star : Icons.star_border,
                color: libro.favorito ? Colors.yellow : Colors.grey[600],
              ),
              onPressed: () => _toggleFavorito(libro),
              tooltip: libro.favorito ? 'Quitar favorito' : 'Marcar favorito',
            ),
            if (libro.paginaActual > 1)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .secondaryContainer
                      .withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Pág. ${libro.paginaActual}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () => _mostrarOpcionesLibro(libro),
            ),
          ],
        ),
        onTap: () => _abrirPdf(libro),
      ),
    );
  }

  void _mostrarOpcionesLibro(Libro libro) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.info),
                title: Text(libro.nombre),
                subtitle: Text('Ruta: ${libro.ruta}'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.note_alt),
                title: const Text('Ver anotaciones'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AnotacionesScreen(libro: libro),
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  libro.favorito ? Icons.star : Icons.star_border,
                  color: libro.favorito ? Colors.yellow : null,
                ),
                title: Text(libro.favorito
                    ? 'Quitar favorito'
                    : 'Marcar como favorito'),
                onTap: () async {
                  Navigator.pop(context);
                  await _toggleFavorito(libro);
                },
              ),
              ListTile(
                leading: const Icon(Icons.category),
                title: const Text('Cambiar categoría'),
                onTap: () async {
                  Navigator.pop(context);
                  final controller =
                      TextEditingController(text: libro.categoria);
                  final nuevaCategoria = await showDialog<String>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Cambiar categoría'),
                      content: TextField(
                        controller: controller,
                        decoration: const InputDecoration(
                            hintText: 'Ej: Tesis, Trabajo'),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(
                              dialogContext, controller.text.trim()),
                          child: const Text('Guardar'),
                        ),
                      ],
                    ),
                  );

                  if (nuevaCategoria != null && nuevaCategoria.isNotEmpty) {
                    await _dbHelper.actualizarCategoriaLibro(
                        libro.pdfId, nuevaCategoria);
                    await _cargarLibros();
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text('Eliminar de la biblioteca'),
                onTap: () async {
                  Navigator.pop(context);
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Confirmar eliminación'),
                      content:
                          Text('¿Eliminar "${libro.nombre}" de la biblioteca?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancelar'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          style:
                              TextButton.styleFrom(foregroundColor: Colors.red),
                          child: const Text('Eliminar'),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    setState(() => _isLoading = true);
                    await _dbHelper.eliminarLibro(libro.pdfId);
                    await _cargarLibros();
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  String _formatearFecha(DateTime fecha) {
    final now = DateTime.now();
    final difference = now.difference(fecha);

    if (difference.inDays == 0) {
      return 'Hoy';
    } else if (difference.inDays == 1) {
      return 'Ayer';
    } else if (difference.inDays < 7) {
      return 'Hace ${difference.inDays} días';
    } else {
      return '${fecha.day}/${fecha.month}/${fecha.year}';
    }
  }
}
