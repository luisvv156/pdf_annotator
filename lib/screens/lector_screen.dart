import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import '../models/libro.dart';
import '../models/anotacion.dart';
import '../database/database_helper.dart';
import '../models/marcador.dart';
import '../utils/constants.dart';
import '../widgets/color_picker_dialog.dart';
import 'anotaciones_screen.dart';
import 'marcadores_screen.dart';

enum _ReaderMenuAction {
  toggleHeader,
  search,
  addNote,
  annotations,
  color,
  bookmarks,
  goToPage,
}

class _LiveTurnState {
  final bool active;
  final bool forward;
  final double progress;

  const _LiveTurnState({
    required this.active,
    required this.forward,
    required this.progress,
  });

  const _LiveTurnState.inactive()
      : active = false,
        forward = true,
        progress = 0;
}

class LectorScreen extends StatefulWidget {
  final Libro libro;

  const LectorScreen({super.key, required this.libro});

  @override
  State<LectorScreen> createState() => _LectorScreenState();
}

class _LectorScreenState extends State<LectorScreen>
    with SingleTickerProviderStateMixin {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  static const double _noteMarkerSizeRel = 0.05;
  static const double _noteTapRadiusPx = 24;
  late PdfViewerController _pdfViewerController;
  final GlobalKey _stackKey = GlobalKey();
  PdfTextSearchResult? _textSearchResult;
  final TextEditingController _searchPdfController = TextEditingController();
  int _currentPage = 1;
  int _totalPages = 0;
  List<Anotacion> _anotaciones = [];
  bool _isBookmarked = false;
  bool _menuVisible = true;
  bool _showSearchBar = false;
  bool _showQuickMenu = false;
  _ReaderMenuAction? _hoveredMenuAction;
  int _searchMatches = 0;
  int _searchCurrentIndex = 0;
  String? _errorMessage;
  bool _isPageTurnForward = true;
  late final AnimationController _pageTurnController;
  late final Animation<double> _pageTurnAnimation;
  final ValueNotifier<_LiveTurnState> _liveTurnState =
      ValueNotifier<_LiveTurnState>(const _LiveTurnState.inactive());
  Offset? _pointerStartPosition;
  int _activePointers = 0;

  // Variables para anotaciones
  Color _selectedColor = Colors.yellow;
  String? _selectedText;
  Rect? _selectedGlobalRegion;
  bool _isSelecting = false;

  @override
  void initState() {
    super.initState();
    _pdfViewerController = PdfViewerController();
    _pageTurnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 430),
    );
    _pageTurnAnimation = CurvedAnimation(
      parent: _pageTurnController,
      curve: Curves.easeOutQuart,
    );
    _currentPage = widget.libro.paginaActual;
    _cargarAnotaciones();
    _verificarMarcador();
    _mostrarAyudaGestosSiEsPrimeraVez();
  }

  @override
  void dispose() {
    _searchPdfController.dispose();
    _textSearchResult?.removeListener(_onSearchResultChanged);
    _pageTurnController.dispose();
    _liveTurnState.dispose();
    super.dispose();
  }

  Future<void> _cargarAnotaciones() async {
    final anotaciones = await _dbHelper.obtenerAnotacionesPorPagina(
      widget.libro.pdfId,
      _currentPage,
    );
    if (mounted) {
      setState(() {
        _anotaciones = anotaciones;
      });
    }
  }

  Future<void> _verificarMarcador() async {
    final marcador = await _dbHelper.obtenerMarcadorEnPagina(
      widget.libro.pdfId,
      _currentPage,
    );
    if (mounted) {
      setState(() {
        _isBookmarked = marcador != null;
      });
    }
  }

  Future<void> _toggleMarcador() async {
    if (_isBookmarked) {
      final marcador = await _dbHelper.obtenerMarcadorEnPagina(
        widget.libro.pdfId,
        _currentPage,
      );
      if (marcador != null) {
        await _dbHelper.eliminarMarcador(marcador.id!);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Marcador eliminado'),
                duration: Duration(seconds: 1)),
          );
        }
      }
    } else {
      await _dbHelper.insertarMarcador(
        Marcador(
          pdfId: widget.libro.pdfId,
          pagina: _currentPage,
          titulo: 'Página $_currentPage',
          fechaCreacion: DateTime.now(),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Marcador agregado'),
              duration: Duration(seconds: 1)),
        );
      }
    }

    setState(() {
      _isBookmarked = !_isBookmarked;
    });
  }

  Future<void> _guardarPaginaActual(int pagina) async {
    if (pagina != _currentPage && mounted) {
      await _dbHelper.actualizarPaginaActual(widget.libro.pdfId, pagina);
      setState(() {
        _currentPage = pagina;
      });
      _cargarAnotaciones();
      _verificarMarcador();
    }
  }

  void _toggleMenu() {
    setState(() {
      _menuVisible = !_menuVisible;
    });
  }

  Future<void> _mostrarAyudaGestosSiEsPrimeraVez() async {
    final prefs = await SharedPreferences.getInstance();
    final shown = prefs.getBool(AppConstants.prefReaderTipsShown) ?? false;
    if (shown || !mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Gestos del lector'),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• Desliza para cambiar de página'),
              SizedBox(height: 6),
              Text('• Pellizca o doble tap para hacer zoom'),
              SizedBox(height: 6),
              Text('• Mantén presionado para crear una nota'),
              SizedBox(height: 6),
              Text('• Selecciona texto para resaltar o subrayar'),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
      await prefs.setBool(AppConstants.prefReaderTipsShown, true);
    });
  }

  // ========== GESTOS Y NAVEGACIÓN ==========
  void _onPageChanged(PdfPageChangedDetails details) {
    _isPageTurnForward = details.newPageNumber >= details.oldPageNumber;
    _liveTurnState.value = const _LiveTurnState.inactive();
    _pageTurnController.forward(from: 0);
    _guardarPaginaActual(details.newPageNumber);
  }

  void _onPointerDown(PointerDownEvent event) {
    _activePointers++;
    if (_activePointers == 1) {
      _pointerStartPosition = event.position;
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_activePointers != 1) return;
    final start = _pointerStartPosition;
    final size = _stackSize;
    if (start == null || size == null || size.width <= 0) return;

    final dx = event.position.dx - start.dx;
    final dy = (event.position.dy - start.dy).abs();
    if (dx.abs() < 8) return;
    if (dx.abs() < dy * 1.15) return;

    final next = _LiveTurnState(
      active: true,
      forward: dx < 0,
      progress: (dx.abs() / size.width).clamp(0.0, 1.0) * 0.92,
    );
    final prev = _liveTurnState.value;
    if ((next.progress - prev.progress).abs() > 0.008 ||
        next.forward != prev.forward ||
        !prev.active) {
      _liveTurnState.value = next;
    }
  }

  void _onPointerUp(PointerEvent event) {
    _activePointers = (_activePointers - 1).clamp(0, 10);
    if (_activePointers == 0) {
      _pointerStartPosition = null;
      if (_liveTurnState.value.active) {
        _liveTurnState.value = const _LiveTurnState.inactive();
      }
    }
  }

  void _onDocumentLoaded(PdfDocumentLoadedDetails details) {
    setState(() {
      _totalPages = details.document.pages.count;
    });
    if (widget.libro.totalPaginas == 0) {
      _dbHelper.actualizarTotalPaginas(
          widget.libro.pdfId, details.document.pages.count);
    }
  }

  // ========== SELECCIÓN DE TEXTO ==========
  void _onTextSelectionChanged(PdfTextSelectionChangedDetails details) {
    setState(() {
      _selectedText = details.selectedText?.trim().isNotEmpty == true
          ? details.selectedText
          : null;
      _selectedGlobalRegion = details.globalSelectedRegion;
      _isSelecting = _selectedText != null && _selectedGlobalRegion != null;
    });
  }

  void _saveHighlight(TipoAnotacion tipo) async {
    final selectedText = _selectedText;
    if (selectedText == null) return;
    final globalRegion = _selectedGlobalRegion;
    if (globalRegion == null) return;

    try {
      final stackBox =
          _stackKey.currentContext?.findRenderObject() as RenderBox?;
      if (stackBox == null) return;

      final localTopLeft = stackBox.globalToLocal(globalRegion.topLeft);
      final size = stackBox.size;

      final relLeft = (localTopLeft.dx / size.width).clamp(0.0, 1.0);
      final relTop = (localTopLeft.dy / size.height).clamp(0.0, 1.0);
      final relW = (globalRegion.width / size.width).clamp(0.001, 1.0);
      final relH = (globalRegion.height / size.height).clamp(0.001, 1.0);

      final rects = [Rect.fromLTWH(relLeft, relTop, relW, relH)];

      final anotacion = Anotacion(
        pdfId: widget.libro.pdfId,
        pagina: _currentPage,
        tipo: tipo,
        color: _selectedColor,
        coordenadas: rects,
        textoSeleccionado: selectedText,
        fechaCreacion: DateTime.now(),
      );

      await _guardarAnotacion(anotacion);
      await _cargarAnotaciones();
      _pdfViewerController.clearSelection();
      setState(() {
        _selectedText = null;
        _selectedGlobalRegion = null;
        _isSelecting = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tipo == TipoAnotacion.highlight
                ? '✓ Texto resaltado'
                : '✓ Texto subrayado'),
            duration: const Duration(milliseconds: 800),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  Future<void> _showColorPicker() async {
    final color = await showDialog<Color>(
      context: context,
      builder: (context) => ColorPickerDialog(initialColor: _selectedColor),
    );

    if (color != null && mounted) {
      setState(() {
        _selectedColor = color;
      });
    }
  }

  // ========== NOTAS FLOTANTES ==========
  Future<void> _addNoteAtPosition(LongPressStartDetails details) async {
    final noteText = await _pedirTextoNota();

    final text = noteText?.trim() ?? '';
    if (text.isNotEmpty && mounted) {
      final relative = _toRelativePosition(details.localPosition);
      if (relative == null) return;

      await _crearNotaEnPosicion(relative, text);
    }
  }

  void _onNoteTap(TapDownDetails details) {
    if (!mounted) return;
    final stackSize = _stackSize;
    if (stackSize == null) return;

    for (final anotacion in _anotaciones) {
      if (anotacion.tipo != TipoAnotacion.note ||
          anotacion.coordenadas.isEmpty) {
        continue;
      }

      final rect = anotacion.coordenadas.first;
      final center = Offset(
        (rect.left + (rect.width / 2)) * stackSize.width,
        (rect.top + (rect.height / 2)) * stackSize.height,
      );

      if ((details.localPosition - center).distance <= _noteTapRadiusPx) {
        _showNoteDialog(anotacion);
        break;
      }
    }
  }

  Size? get _stackSize {
    final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.size;
  }

  Offset? _toRelativePosition(Offset localPosition) {
    final size = _stackSize;
    if (size == null || size.width <= 0 || size.height <= 0) return null;

    final relativeX = (localPosition.dx / size.width).clamp(0.0, 1.0);
    final relativeY = (localPosition.dy / size.height).clamp(0.0, 1.0);
    return Offset(relativeX, relativeY);
  }

  Future<void> _guardarAnotacion(Anotacion anotacion) async {
    final id = await _dbHelper.insertarAnotacion(anotacion);
    if (id <= 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar la anotación')),
      );
    }
  }

  Future<String?> _pedirTextoNota() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nueva nota'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Escribe tu nota aquí...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  Future<void> _crearNotaEnPosicion(Offset relative, String text) async {
    final anotacion = Anotacion(
      pdfId: widget.libro.pdfId,
      pagina: _currentPage,
      tipo: TipoAnotacion.note,
      color: Colors.blue,
      coordenadas: [
        Rect.fromLTWH(
          relative.dx,
          relative.dy,
          _noteMarkerSizeRel,
          _noteMarkerSizeRel,
        ),
      ],
      contenidoNota: text,
      fechaCreacion: DateTime.now(),
    );

    await _guardarAnotacion(anotacion);
    await _cargarAnotaciones();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('✓ Nota agregada'),
            duration: Duration(milliseconds: 800)),
      );
    }
  }

  Future<void> _abrirPantallaAnotaciones() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AnotacionesScreen(libro: widget.libro),
      ),
    );
    await _cargarAnotaciones();
  }

  Future<void> _onReaderMenuAction(_ReaderMenuAction action) async {
    switch (action) {
      case _ReaderMenuAction.toggleHeader:
        setState(() => _menuVisible = !_menuVisible);
        break;
      case _ReaderMenuAction.search:
        _toggleSearchBar();
        break;
      case _ReaderMenuAction.addNote:
        final noteText = await _pedirTextoNota();
        final text = noteText?.trim() ?? '';
        if (text.isEmpty) return;
        await _crearNotaEnPosicion(const Offset(0.5, 0.2), text);
        break;
      case _ReaderMenuAction.annotations:
        await _abrirPantallaAnotaciones();
        break;
      case _ReaderMenuAction.color:
        await _showColorPicker();
        break;
      case _ReaderMenuAction.bookmarks:
        await _openBookmarks();
        break;
      case _ReaderMenuAction.goToPage:
        await _goToPageDialog();
        break;
    }
  }

  String _menuActionLabel(_ReaderMenuAction action) {
    switch (action) {
      case _ReaderMenuAction.toggleHeader:
        return _menuVisible ? 'Ocultar encabezado' : 'Mostrar encabezado';
      case _ReaderMenuAction.search:
        return 'Buscar en documento';
      case _ReaderMenuAction.addNote:
        return 'Agregar nota escrita';
      case _ReaderMenuAction.annotations:
        return 'Ver anotaciones';
      case _ReaderMenuAction.color:
        return 'Color de anotación';
      case _ReaderMenuAction.bookmarks:
        return 'Marcadores';
      case _ReaderMenuAction.goToPage:
        return 'Ir a página';
    }
  }

  IconData _menuActionIcon(_ReaderMenuAction action) {
    switch (action) {
      case _ReaderMenuAction.toggleHeader:
        return _menuVisible
            ? Icons.visibility_off_outlined
            : Icons.visibility_outlined;
      case _ReaderMenuAction.search:
        return Icons.search;
      case _ReaderMenuAction.addNote:
        return Icons.sticky_note_2_outlined;
      case _ReaderMenuAction.annotations:
        return Icons.note_alt_outlined;
      case _ReaderMenuAction.color:
        return Icons.color_lens_outlined;
      case _ReaderMenuAction.bookmarks:
        return Icons.bookmarks_outlined;
      case _ReaderMenuAction.goToPage:
        return Icons.format_list_numbered;
    }
  }

  Future<void> _executeQuickMenuAction(_ReaderMenuAction action) async {
    setState(() {
      _showQuickMenu = false;
      _hoveredMenuAction = null;
    });
    await _onReaderMenuAction(action);
  }

  void _showNoteDialog(Anotacion anotacion) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nota'),
        content: Text(anotacion.contenidoNota ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
          if (anotacion.id != null)
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                await _editarNota(anotacion);
              },
              child: const Text('Editar'),
            ),
          if (anotacion.id != null)
            TextButton(
              onPressed: () async {
                await _dbHelper.eliminarAnotacion(anotacion.id!);
                await _cargarAnotaciones();
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Nota eliminada'),
                        duration: Duration(seconds: 1)),
                  );
                }
              },
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Eliminar'),
            ),
        ],
      ),
    );
  }

  Future<void> _editarNota(Anotacion anotacion) async {
    final controller =
        TextEditingController(text: anotacion.contenidoNota ?? '');
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar nota'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          decoration: const InputDecoration(hintText: 'Contenido de la nota'),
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

    if (updated == null || updated.isEmpty || anotacion.id == null) return;
    await _dbHelper.actualizarNota(anotacion.id!, updated);
    await _cargarAnotaciones();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota actualizada')),
      );
    }
  }

  void _toggleSearchBar() {
    setState(() {
      _showSearchBar = !_showSearchBar;
      if (!_showSearchBar) {
        _clearSearch();
      }
    });
  }

  void _clearSearch() {
    _textSearchResult?.clear();
    _textSearchResult?.removeListener(_onSearchResultChanged);
    _textSearchResult = null;
    _searchPdfController.clear();
    _searchMatches = 0;
    _searchCurrentIndex = 0;
  }

  void _startSearch() {
    final query = _searchPdfController.text.trim();
    if (query.isEmpty) return;
    _textSearchResult?.removeListener(_onSearchResultChanged);
    _textSearchResult = _pdfViewerController.searchText(query);
    _textSearchResult?.addListener(_onSearchResultChanged);
  }

  void _onSearchResultChanged() {
    final result = _textSearchResult;
    if (!mounted || result == null) return;
    setState(() {
      _searchMatches = result.totalInstanceCount;
      _searchCurrentIndex = result.currentInstanceIndex;
    });
  }

  Future<void> _goToPageDialog() async {
    final controller = TextEditingController(text: _currentPage.toString());
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ir a página'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: _totalPages > 0 ? '1 - $_totalPages' : 'Número de página',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              Navigator.pop(dialogContext, value);
            },
            child: const Text('Ir'),
          ),
        ],
      ),
    );

    if (selected == null) return;
    if (selected < 1 || (_totalPages > 0 && selected > _totalPages)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Página fuera de rango')),
        );
      }
      return;
    }

    _pdfViewerController.jumpToPage(selected);
  }

  Future<void> _openBookmarks() async {
    final page = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => MarcadoresScreen(libro: widget.libro),
      ),
    );
    if (page != null) {
      _pdfViewerController.jumpToPage(page);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        key: _stackKey,
        children: [
          // Visor PDF con gestos nativos
          if (File(widget.libro.ruta).existsSync())
            Listener(
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerUp,
              child: GestureDetector(
                onTap: _toggleMenu,
                onLongPressStart: _addNoteAtPosition,
                onTapDown: _onNoteTap,
                child: SfPdfViewer.file(
                  File(widget.libro.ruta),
                  controller: _pdfViewerController,
                  onPageChanged: _onPageChanged,
                  onDocumentLoaded: _onDocumentLoaded,
                  onTextSelectionChanged: _onTextSelectionChanged,
                  pageLayoutMode: PdfPageLayoutMode.single,
                  scrollDirection: PdfScrollDirection.horizontal,
                  pageSpacing: 0,
                  canShowPaginationDialog: true,
                  canShowScrollHead: false,
                  enableDoubleTapZooming: true,
                  enableTextSelection: true,
                ),
              ),
            )
          else
            _buildErrorWidget(),

          if (_errorMessage != null) _buildErrorOverlay(),

          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation:
                    Listenable.merge([_pageTurnAnimation, _liveTurnState]),
                builder: (context, child) {
                  final live = _liveTurnState.value;
                  final progress =
                      live.active ? live.progress : _pageTurnAnimation.value;
                  final forward =
                      live.active ? live.forward : _isPageTurnForward;
                  if (progress == 0) {
                    return const SizedBox.shrink();
                  }
                  return RepaintBoundary(
                    child: CustomPaint(
                      painter: PageTurnOverlayPainter(
                        progress: progress,
                        forward: forward,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Overlay de anotaciones
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: AnotacionesPainter(_anotaciones),
                size: Size.infinite,
              ),
            ),
          ),

          // Barra de herramientas de selección
          if (_isSelecting) _buildSelectionToolbar(),

          // Menú superior
          if (_menuVisible) _buildTopMenu(),

          if (_showQuickMenu)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() {
                  _showQuickMenu = false;
                  _hoveredMenuAction = null;
                }),
              ),
            ),

          _buildFloatingReaderMenu(),

          if (_showSearchBar) _buildSearchBar(),
        ],
      ),
    );
  }

  Widget _buildSelectionToolbar() {
    return Positioned(
      top: 70,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 10,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: _selectedColor,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.grey.shade300),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.color_lens),
                onPressed: _showColorPicker,
              ),
              const VerticalDivider(),
              ElevatedButton.icon(
                onPressed: () => _saveHighlight(TipoAnotacion.highlight),
                icon: const Icon(Icons.highlight),
                label: const Text('Resaltar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _selectedColor,
                  foregroundColor: Colors.black87,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _saveHighlight(TipoAnotacion.underline),
                icon: const Icon(Icons.format_underline),
                label: const Text('Subrayar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _selectedColor.withValues(alpha: 0.3),
                  foregroundColor: Colors.black87,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  _pdfViewerController.clearSelection();
                  setState(() {
                    _isSelecting = false;
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            'Archivo no encontrado',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text('Ruta: ${widget.libro.ruta}'),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Volver'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorOverlay() {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(16),
        color: Colors.black54,
        child: Text(
          'Error: $_errorMessage',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildTopMenu() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 10,
      right: 10,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context, true),
              tooltip: 'Volver',
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.libro.nombre,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$_currentPage / ${_totalPages > 0 ? _totalPages : '-'}',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: _isBookmarked ? Colors.amber : Colors.white,
              ),
              onPressed: _toggleMarcador,
              tooltip: 'Marcar página',
            ),
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_up, color: Colors.white),
              onPressed: _toggleMenu,
              tooltip: 'Ocultar menú',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingReaderMenu() {
    return Positioned(
      top: _menuVisible
          ? MediaQuery.of(context).padding.top + 66
          : MediaQuery.of(context).padding.top + 12,
      right: 12,
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_showQuickMenu && _hoveredMenuAction != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8, right: 2),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _menuActionLabel(_hoveredMenuAction!),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: !_showQuickMenu
                  ? const SizedBox.shrink()
                  : Container(
                      key: const ValueKey('quick_menu'),
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildQuickMenuIconButton(_ReaderMenuAction.search),
                          const SizedBox(height: 8),
                          _buildQuickMenuIconButton(_ReaderMenuAction.addNote),
                          const SizedBox(height: 8),
                          _buildQuickMenuIconButton(
                              _ReaderMenuAction.annotations),
                          const SizedBox(height: 8),
                          _buildQuickMenuIconButton(_ReaderMenuAction.color),
                          const SizedBox(height: 8),
                          _buildQuickMenuIconButton(
                              _ReaderMenuAction.bookmarks),
                          const SizedBox(height: 8),
                          _buildQuickMenuIconButton(_ReaderMenuAction.goToPage),
                          const SizedBox(height: 8),
                          _buildQuickMenuIconButton(
                              _ReaderMenuAction.toggleHeader),
                        ],
                      ),
                    ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0.14),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: IconButton(
                    tooltip: 'Menú',
                    icon: const Icon(Icons.menu_rounded, color: Colors.white),
                    onPressed: () => setState(() {
                      _showQuickMenu = !_showQuickMenu;
                      if (!_showQuickMenu) {
                        _hoveredMenuAction = null;
                      }
                    }),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickMenuIconButton(_ReaderMenuAction action) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredMenuAction = action),
      onExit: (_) => setState(() {
        if (_hoveredMenuAction == action) _hoveredMenuAction = null;
      }),
      child: Tooltip(
        message: _menuActionLabel(action),
        waitDuration: const Duration(milliseconds: 200),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _executeQuickMenuAction(action),
          child: Ink(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),
            child: Icon(
              _menuActionIcon(action),
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 72,
      left: 12,
      right: 12,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchPdfController,
                  onSubmitted: (_) => _startSearch(),
                  decoration: const InputDecoration(
                    hintText: 'Buscar en PDF...',
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
              if (_searchMatches > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text('$_searchCurrentIndex/$_searchMatches'),
                ),
              IconButton(
                tooltip: 'Buscar',
                onPressed: _startSearch,
                icon: const Icon(Icons.search),
              ),
              IconButton(
                tooltip: 'Anterior',
                onPressed: _searchMatches > 0
                    ? () => _textSearchResult?.previousInstance()
                    : null,
                icon: const Icon(Icons.keyboard_arrow_up),
              ),
              IconButton(
                tooltip: 'Siguiente',
                onPressed: _searchMatches > 0
                    ? () => _textSearchResult?.nextInstance()
                    : null,
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
              IconButton(
                tooltip: 'Cerrar búsqueda',
                onPressed: _toggleSearchBar,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AnotacionesPainter extends CustomPainter {
  final List<Anotacion> anotaciones;

  AnotacionesPainter(this.anotaciones);

  @override
  void paint(Canvas canvas, Size size) {
    for (var anotacion in anotaciones) {
      if (anotacion.tipo == TipoAnotacion.draw) {
        final drawPaint = Paint()
          ..color = anotacion.color
          ..strokeWidth =
              ((anotacion.estilo?['strokeWidthRel'] as num?)?.toDouble() ??
                      0.0035) *
                  size.width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke;

        final pointsRaw = anotacion.estilo?['points'];
        if (pointsRaw is List && pointsRaw.length > 1) {
          final path = Path();
          final first = pointsRaw.first;
          if (first is Map) {
            path.moveTo(
              ((first['x'] as num?)?.toDouble() ?? 0) * size.width,
              ((first['y'] as num?)?.toDouble() ?? 0) * size.height,
            );
          }
          for (int i = 1; i < pointsRaw.length; i++) {
            final p = pointsRaw[i];
            if (p is! Map) continue;
            path.lineTo(
              ((p['x'] as num?)?.toDouble() ?? 0) * size.width,
              ((p['y'] as num?)?.toDouble() ?? 0) * size.height,
            );
          }
          canvas.drawPath(path, drawPaint);
        }
        continue;
      }

      for (var rect in anotacion.coordenadas) {
        final rectAbsoluto = Rect.fromLTWH(
          rect.left * size.width,
          rect.top * size.height,
          rect.width * size.width,
          rect.height * size.height,
        );

        switch (anotacion.tipo) {
          case TipoAnotacion.highlight:
            final paint = Paint()
              ..color = anotacion.color.withValues(alpha: 0.3)
              ..style = PaintingStyle.fill;
            canvas.drawRect(rectAbsoluto, paint);
            break;

          case TipoAnotacion.underline:
            final paint = Paint()
              ..color = anotacion.color
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke;
            canvas.drawLine(
              Offset(rectAbsoluto.left, rectAbsoluto.bottom),
              Offset(rectAbsoluto.right, rectAbsoluto.bottom),
              paint,
            );
            break;

          case TipoAnotacion.note:
            final paint = Paint()
              ..color = Colors.blue.withValues(alpha: 0.2)
              ..style = PaintingStyle.fill;

            canvas.drawCircle(rectAbsoluto.center, 20, paint);

            final textPainter = TextPainter(
              text: TextSpan(
                text: '📝',
                style: const TextStyle(fontSize: 20),
              ),
              textDirection: TextDirection.ltr,
            );
            textPainter.layout();
            textPainter.paint(
              canvas,
              Offset(rectAbsoluto.center.dx - 10, rectAbsoluto.center.dy - 10),
            );
            break;

          default:
            break;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant AnotacionesPainter oldDelegate) {
    return oldDelegate.anotaciones != anotaciones;
  }
}

class PageTurnOverlayPainter extends CustomPainter {
  final double progress;
  final bool forward;

  PageTurnOverlayPainter({
    required this.progress,
    required this.forward,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.01 || size.width <= 0 || size.height <= 0) return;

    // Intensidad máxima en el medio del gesto, como sensación de "doblez".
    final intensity = Curves.easeOut.transform(
      (1 - ((p - 0.5).abs() * 2)).clamp(0.0, 1.0),
    );
    final foldX = forward ? size.width * (1 - p) : size.width * p;
    final curveDepth = (size.width * 0.08) * intensity;
    final shadowSpread = size.width * (0.32 + (0.12 * intensity));

    // Área de "hoja levantada" (lado que gira).
    final pagePath = Path();
    if (forward) {
      pagePath.moveTo(foldX, 0);
      pagePath.quadraticBezierTo(foldX + curveDepth, size.height * 0.22,
          foldX + curveDepth * 0.7, size.height * 0.5);
      pagePath.quadraticBezierTo(
          foldX + curveDepth, size.height * 0.78, foldX, size.height);
      pagePath.lineTo(size.width, size.height);
      pagePath.lineTo(size.width, 0);
      pagePath.close();
    } else {
      pagePath.moveTo(foldX, 0);
      pagePath.quadraticBezierTo(foldX - curveDepth, size.height * 0.22,
          foldX - curveDepth * 0.7, size.height * 0.5);
      pagePath.quadraticBezierTo(
          foldX - curveDepth, size.height * 0.78, foldX, size.height);
      pagePath.lineTo(0, size.height);
      pagePath.lineTo(0, 0);
      pagePath.close();
    }

    // Parte trasera de la hoja (tono claro cálido, estilo Kindle).
    final backPaint = Paint()
      ..shader = LinearGradient(
        begin: forward ? Alignment.centerLeft : Alignment.centerRight,
        end: forward ? Alignment.centerRight : Alignment.centerLeft,
        colors: [
          const Color(0xFFF5F2E8).withValues(alpha: 0.30 + (0.18 * intensity)),
          Colors.white.withValues(alpha: 0.10 + (0.12 * intensity)),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(pagePath, backPaint);

    // Sombra proyectada sobre la página base.
    final shadowRect = Rect.fromLTWH(
      forward ? foldX - shadowSpread : foldX,
      0,
      shadowSpread,
      size.height,
    );
    final shadowPaint = Paint()
      ..shader = LinearGradient(
        begin: forward ? Alignment.centerRight : Alignment.centerLeft,
        end: forward ? Alignment.centerLeft : Alignment.centerRight,
        colors: [
          Colors.black.withValues(alpha: 0.22 + (0.26 * intensity)),
          Colors.transparent,
        ],
      ).createShader(shadowRect);
    canvas.drawRect(shadowRect, shadowPaint);

    // Brillo en el canto de la hoja.
    final edgePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45 + (0.25 * intensity))
      ..strokeWidth = 2.1;
    canvas.drawLine(Offset(foldX, 0), Offset(foldX, size.height), edgePaint);
  }

  @override
  bool shouldRepaint(covariant PageTurnOverlayPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.forward != forward;
  }
}
