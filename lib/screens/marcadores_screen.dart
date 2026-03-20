import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../models/libro.dart';
import '../models/marcador.dart';

class MarcadoresScreen extends StatefulWidget {
  final Libro libro;

  const MarcadoresScreen({super.key, required this.libro});

  @override
  State<MarcadoresScreen> createState() => _MarcadoresScreenState();
}

class _MarcadoresScreenState extends State<MarcadoresScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  bool _loading = true;
  List<Marcador> _marcadores = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await _dbHelper.obtenerMarcadores(widget.libro.pdfId);
    if (mounted) {
      setState(() {
        _marcadores = data;
        _loading = false;
      });
    }
  }

  Future<void> _editarMarcador(Marcador marcador) async {
    final titleController = TextEditingController(
        text: marcador.titulo ?? 'Página ${marcador.pagina}');
    final descController =
        TextEditingController(text: marcador.descripcion ?? '');

    final updated = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar marcador'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Título'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: descController,
              decoration: const InputDecoration(labelText: 'Descripción'),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (updated == true && marcador.id != null) {
      final marcadorActualizado = Marcador(
        id: marcador.id,
        pdfId: marcador.pdfId,
        pagina: marcador.pagina,
        titulo: titleController.text,
        descripcion: descController.text,
        fechaCreacion: marcador.fechaCreacion,
      );
      await _dbHelper.actualizarMarcador(marcadorActualizado);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Marcadores')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _marcadores.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bookmarks_outlined,
                        size: 58,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 10),
                      const Text('No hay marcadores en este libro'),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _marcadores.length,
                  itemBuilder: (context, index) {
                    final m = _marcadores[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .secondaryContainer
                              .withValues(alpha: 0.6),
                          child: const Icon(Icons.bookmark_outline),
                        ),
                        title: Text(m.titulo ?? 'Página ${m.pagina}'),
                        subtitle: Text(
                          m.descripcion?.isNotEmpty == true
                              ? 'Página ${m.pagina} • ${m.descripcion}'
                              : 'Página ${m.pagina}',
                        ),
                        onTap: () => Navigator.pop(context, m.pagina),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editarMarcador(m),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              color: Colors.red,
                              onPressed: () async {
                                if (m.id == null) return;
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (dialogContext) => AlertDialog(
                                    title: const Text('Eliminar marcador'),
                                    content: const Text(
                                        'Esta acción no se puede deshacer.'),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogContext, false),
                                        child: const Text('Cancelar'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogContext, true),
                                        child: const Text('Eliminar'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await _dbHelper.eliminarMarcador(m.id!);
                                  await _load();
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
