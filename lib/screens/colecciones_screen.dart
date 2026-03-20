import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../models/libro.dart';
import 'lector_screen.dart';

class ColeccionesScreen extends StatefulWidget {
  const ColeccionesScreen({super.key});

  @override
  State<ColeccionesScreen> createState() => _ColeccionesScreenState();
}

class _ColeccionesScreenState extends State<ColeccionesScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  bool _loading = true;
  List<Map<String, dynamic>> _colecciones = [];

  @override
  void initState() {
    super.initState();
    _cargarColecciones();
  }

  Future<void> _cargarColecciones() async {
    final data = await _dbHelper.obtenerResumenColecciones();
    if (mounted) {
      setState(() {
        _colecciones = data;
        _loading = false;
      });
    }
  }

  Future<void> _abrirColeccion(String categoria) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ColeccionDetalleScreen(categoria: categoria),
      ),
    );
    _cargarColecciones();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Colecciones')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _colecciones.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.folder_copy_outlined,
                        size: 58,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 10),
                      const Text('No hay colecciones todavía'),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _cargarColecciones,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _colecciones.length,
                    itemBuilder: (context, index) {
                      final item = _colecciones[index];
                      final categoria =
                          (item['categoria'] as String?) ?? 'General';
                      final total = (item['total_libros'] as int?) ?? 0;
                      final favoritos = (item['total_favoritos'] as int?) ?? 0;
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .secondaryContainer
                                .withValues(alpha: 0.6),
                            child: const Icon(Icons.folder_copy_outlined),
                          ),
                          title: Text(categoria),
                          subtitle:
                              Text('$total libros • $favoritos favoritos'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _abrirColeccion(categoria),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

class _ColeccionDetalleScreen extends StatefulWidget {
  final String categoria;

  const _ColeccionDetalleScreen({required this.categoria});

  @override
  State<_ColeccionDetalleScreen> createState() =>
      _ColeccionDetalleScreenState();
}

class _ColeccionDetalleScreenState extends State<_ColeccionDetalleScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  bool _loading = true;
  List<Libro> _libros = [];
  _ColeccionSort _sort = _ColeccionSort.lastRead;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _selectionMode = false;
  final Set<String> _selectedPdfIds = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final data = await _dbHelper.obtenerLibrosPorCategoria(widget.categoria);
    if (mounted) {
      setState(() {
        _libros = data;
        _ordenarLibros();
        _loading = false;
      });
    }
  }

  void _ordenarLibros() {
    switch (_sort) {
      case _ColeccionSort.lastRead:
        _libros.sort((a, b) {
          final ad = a.ultimaLectura ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bd = b.ultimaLectura ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bd.compareTo(ad);
        });
        break;
      case _ColeccionSort.name:
        _libros.sort(
            (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
        break;
      case _ColeccionSort.progress:
        double p(Libro l) =>
            l.totalPaginas > 0 ? l.paginaActual / l.totalPaginas : 0;
        _libros.sort((a, b) => p(b).compareTo(p(a)));
        break;
    }
  }

  Future<void> _toggleFavorito(Libro libro) async {
    await _dbHelper.actualizarFavoritoLibro(libro.pdfId, !libro.favorito);
    await _cargar();
  }

  Future<void> _cambiarCategoria(Libro libro) async {
    final controller = TextEditingController(text: libro.categoria);
    final nueva = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cambiar categoría'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'Ej: Tesis, Trabajo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (nueva != null) {
      await _dbHelper.actualizarCategoriaLibro(libro.pdfId, nueva);
      await _cargar();
    }
  }

  Future<void> _moverSeleccionadosCategoria() async {
    if (_selectedPdfIds.isEmpty) return;
    final controller = TextEditingController();
    final nueva = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mover seleccionados'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'Nueva categoría'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Mover'),
          ),
        ],
      ),
    );
    if (nueva == null || nueva.isEmpty) return;
    for (final pdfId in _selectedPdfIds) {
      await _dbHelper.actualizarCategoriaLibro(pdfId, nueva);
    }
    if (mounted) {
      setState(() {
        _selectionMode = false;
        _selectedPdfIds.clear();
      });
    }
    await _cargar();
  }

  List<Libro> get _librosFiltrados {
    if (_searchQuery.isEmpty) return _libros;
    return _libros
        .where(
          (l) => l.nombre.toLowerCase().contains(_searchQuery.toLowerCase()),
        )
        .toList();
  }

  void _onLibroTap(Libro libro) async {
    if (_selectionMode) {
      setState(() {
        if (_selectedPdfIds.contains(libro.pdfId)) {
          _selectedPdfIds.remove(libro.pdfId);
        } else {
          _selectedPdfIds.add(libro.pdfId);
        }
        if (_selectedPdfIds.isEmpty) {
          _selectionMode = false;
        }
      });
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LectorScreen(libro: libro),
      ),
    );
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _selectionMode
            ? Text('${_selectedPdfIds.length} seleccionados')
            : Text('Colección: ${widget.categoria}'),
        actions: [
          if (_selectionMode)
            IconButton(
              tooltip: 'Mover seleccionados',
              onPressed: _moverSeleccionadosCategoria,
              icon: const Icon(Icons.drive_file_move_outline),
            ),
          if (_selectionMode)
            IconButton(
              tooltip: 'Cancelar selección',
              onPressed: () {
                setState(() {
                  _selectionMode = false;
                  _selectedPdfIds.clear();
                });
              },
              icon: const Icon(Icons.close),
            ),
          PopupMenuButton<_ColeccionSort>(
            initialValue: _sort,
            onSelected: (value) {
              setState(() {
                _sort = value;
                _ordenarLibros();
              });
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _ColeccionSort.lastRead,
                child: Text('Ordenar: último leído'),
              ),
              PopupMenuItem(
                value: _ColeccionSort.name,
                child: Text('Ordenar: nombre'),
              ),
              PopupMenuItem(
                value: _ColeccionSort.progress,
                child: Text('Ordenar: progreso'),
              ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _libros.isEmpty
              ? const Center(child: Text('No hay libros en esta colección'))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                        decoration: InputDecoration(
                          hintText: 'Buscar en colección...',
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
                        ),
                      ),
                    ),
                    Expanded(
                      child: _librosFiltrados.isEmpty
                          ? const Center(child: Text('Sin resultados'))
                          : ListView.builder(
                              itemCount: _librosFiltrados.length,
                              itemBuilder: (context, index) {
                                final libro = _librosFiltrados[index];
                                final progress = libro.totalPaginas > 0
                                    ? (libro.paginaActual /
                                            libro.totalPaginas *
                                            100)
                                        .round()
                                    : 0;
                                final selected =
                                    _selectedPdfIds.contains(libro.pdfId);
                                return ListTile(
                                  leading: _selectionMode
                                      ? Checkbox(
                                          value: selected,
                                          onChanged: (_) => _onLibroTap(libro),
                                        )
                                      : const Icon(Icons.picture_as_pdf),
                                  title: Text(
                                    libro.nombre,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                      '${libro.totalPaginas} páginas • ${libro.favorito ? "★ Favorito" : "Normal"} • $progress%'),
                                  onTap: () => _onLibroTap(libro),
                                  onLongPress: () {
                                    setState(() {
                                      _selectionMode = true;
                                      _selectedPdfIds.add(libro.pdfId);
                                    });
                                  },
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (value) {
                                      if (value == 'fav') {
                                        _toggleFavorito(libro);
                                      } else if (value == 'cat') {
                                        _cambiarCategoria(libro);
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      PopupMenuItem(
                                        value: 'fav',
                                        child: Text(libro.favorito
                                            ? 'Quitar de favoritos'
                                            : 'Marcar como favorito'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'cat',
                                        child: Text('Cambiar categoría'),
                                      ),
                                    ],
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

enum _ColeccionSort { lastRead, name, progress }
