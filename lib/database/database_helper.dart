import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import '../models/libro.dart';
import '../models/anotacion.dart';
import '../models/marcador.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    Directory documentsDirectory = await getApplicationDocumentsDirectory();
    String path = join(documentsDirectory.path, 'pdf_annotator.db');

    return await openDatabase(
      path,
      version: 2,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE libros(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pdf_id TEXT UNIQUE NOT NULL,
        nombre TEXT NOT NULL,
        ruta TEXT NOT NULL,
        tamano INTEGER,
        fecha_agregado TEXT,
        ultima_lectura TEXT,
        pagina_actual INTEGER DEFAULT 1,
        total_paginas INTEGER,
        portada BLOB,
        metadata_json TEXT,
        favorito INTEGER DEFAULT 0,
        categoria TEXT DEFAULT 'General'
      )
    ''');

    await db.execute('''
      CREATE TABLE anotaciones(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pdf_id TEXT NOT NULL,
        pagina INTEGER NOT NULL,
        tipo TEXT NOT NULL,
        color TEXT,
        coordenadas_json TEXT NOT NULL,
        texto_seleccionado TEXT,
        contenido_nota TEXT,
        fecha_creacion TEXT,
        estilo_json TEXT,
        orden_z INTEGER DEFAULT 0,
        FOREIGN KEY (pdf_id) REFERENCES libros (pdf_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE marcadores(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pdf_id TEXT NOT NULL,
        pagina INTEGER NOT NULL,
        titulo TEXT,
        descripcion TEXT,
        fecha_creacion TEXT,
        FOREIGN KEY (pdf_id) REFERENCES libros (pdf_id) ON DELETE CASCADE
      )
    ''');

    await _createAiDocumentsTable(db);

    // Índices para mejorar rendimiento
    await db.execute(
        'CREATE INDEX idx_libros_ultima_lectura ON libros(ultima_lectura DESC);');
    await db.execute(
        'CREATE INDEX idx_anotaciones_pdf_pagina ON anotaciones(pdf_id, pagina);');
    await db.execute(
        'CREATE INDEX idx_marcadores_pdf ON marcadores(pdf_id, pagina);');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createAiDocumentsTable(db);
    }
  }

  Future<void> _createAiDocumentsTable(Database db) async {
    await db.execute('''
      CREATE TABLE ai_documents(
        pdf_id TEXT PRIMARY KEY,
        extracted_text TEXT,
        text_preview TEXT,
        total_characters INTEGER DEFAULT 0,
        page_count INTEGER DEFAULT 0,
        source_size INTEGER,
        source_modified_ms INTEGER,
        extracted_at TEXT,
        FOREIGN KEY (pdf_id) REFERENCES libros (pdf_id) ON DELETE CASCADE
      )
    ''');
  }

  // ========== LIBROS ==========
  Future<int> insertarLibro(Libro libro) async {
    Database db = await database;
    return await db.insert('libros', libro.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Libro>> obtenerLibros() async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'libros',
      orderBy: 'ultima_lectura DESC',
    );
    return List.generate(maps.length, (i) {
      return Libro.fromMap(maps[i]);
    });
  }

  Future<List<Libro>> buscarLibrosPorNombre(String termino) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'libros',
      where: 'nombre LIKE ?',
      whereArgs: ['%$termino%'],
      orderBy: 'ultima_lectura DESC',
    );
    return List.generate(maps.length, (i) {
      return Libro.fromMap(maps[i]);
    });
  }

  Future<Libro?> obtenerLibro(String pdfId) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'libros',
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
    if (maps.isNotEmpty) {
      return Libro.fromMap(maps.first);
    }
    return null;
  }

  Future<Libro?> obtenerLibroPorRuta(String ruta) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'libros',
      where: 'ruta = ?',
      whereArgs: [ruta],
    );
    if (maps.isNotEmpty) {
      return Libro.fromMap(maps.first);
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> obtenerResumenColecciones() async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.rawQuery('''
      SELECT
        COALESCE(categoria, 'General') AS categoria,
        COUNT(*) AS total_libros,
        SUM(favorito) AS total_favoritos
      FROM libros
      GROUP BY COALESCE(categoria, 'General')
      ORDER BY total_libros DESC
    ''');
    return maps;
  }

  Future<List<Libro>> obtenerLibrosPorCategoria(String categoria) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'libros',
      where: 'categoria = ?',
      whereArgs: [categoria],
      orderBy: 'ultima_lectura DESC',
    );
    return List.generate(maps.length, (i) => Libro.fromMap(maps[i]));
  }

  Future<void> actualizarPaginaActual(String pdfId, int pagina) async {
    Database db = await database;
    await db.update(
      'libros',
      {
        'pagina_actual': pagina,
        'ultima_lectura': DateTime.now().toIso8601String()
      },
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
  }

  Future<void> actualizarTotalPaginas(String pdfId, int total) async {
    Database db = await database;
    await db.update(
      'libros',
      {'total_paginas': total},
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
  }

  Future<void> actualizarPortada(String pdfId, Uint8List portada) async {
    Database db = await database;
    await db.update(
      'libros',
      {'portada': portada},
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
  }

  Future<void> actualizarFavoritoLibro(String pdfId, bool favorito) async {
    Database db = await database;
    await db.update(
      'libros',
      {'favorito': favorito ? 1 : 0},
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
  }

  Future<void> actualizarCategoriaLibro(String pdfId, String categoria) async {
    Database db = await database;
    await db.update(
      'libros',
      {'categoria': categoria},
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
  }

  Future<void> actualizarMetadataLibro(
      String pdfId, Map<String, dynamic> metadata) async {
    Database db = await database;
    final libroActual = await obtenerLibro(pdfId);
    final mergedMetadata = <String, dynamic>{
      ...?libroActual?.metadata,
      ...metadata,
    };
    await db.update(
      'libros',
      {'metadata_json': jsonEncode(mergedMetadata)},
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
  }

  Future<void> guardarAnalisisAiLibro(
      String pdfId, Map<String, dynamic> aiMetadata) async {
    await actualizarMetadataLibro(pdfId, aiMetadata);
  }

  Future<void> guardarDocumentoAi({
    required String pdfId,
    required String extractedText,
    required String previewText,
    required int totalCharacters,
    required int pageCount,
    required int sourceSize,
    required int sourceModifiedMs,
  }) async {
    final db = await database;
    await db.insert(
      'ai_documents',
      {
        'pdf_id': pdfId,
        'extracted_text': extractedText,
        'text_preview': previewText,
        'total_characters': totalCharacters,
        'page_count': pageCount,
        'source_size': sourceSize,
        'source_modified_ms': sourceModifiedMs,
        'extracted_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>?> obtenerDocumentoAi(String pdfId) async {
    final db = await database;
    final maps = await db.query(
      'ai_documents',
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return maps.first;
  }

  Future<int> eliminarLibro(String pdfId) async {
    Database db = await database;
    return await db.delete(
      'libros',
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
    );
  }

  // ========== ANOTACIONES ==========
  Future<int> insertarAnotacion(Anotacion anotacion) async {
    Database db = await database;
    return await db.insert('anotaciones', anotacion.toMap());
  }

  Future<List<Anotacion>> obtenerAnotacionesPorPagina(
      String pdfId, int pagina) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'anotaciones',
      where: 'pdf_id = ? AND pagina = ?',
      whereArgs: [pdfId, pagina],
      orderBy: 'orden_z ASC',
    );
    return List.generate(maps.length, (i) => Anotacion.fromMap(maps[i]));
  }

  Future<List<Anotacion>> obtenerTodasAnotaciones(String pdfId) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'anotaciones',
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
      orderBy: 'pagina ASC, fecha_creacion DESC',
    );
    return List.generate(maps.length, (i) => Anotacion.fromMap(maps[i]));
  }

  Future<int> eliminarAnotacion(int id) async {
    Database db = await database;
    return await db.delete(
      'anotaciones',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> actualizarNota(int id, String nuevoContenido) async {
    Database db = await database;
    return await db.update(
      'anotaciones',
      {'contenido_nota': nuevoContenido},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> eliminarAnotacionesDePagina(String pdfId, int pagina) async {
    Database db = await database;
    return await db.delete(
      'anotaciones',
      where: 'pdf_id = ? AND pagina = ?',
      whereArgs: [pdfId, pagina],
    );
  }

  // ========== MARCADORES ==========
  Future<int> insertarMarcador(Marcador marcador) async {
    Database db = await database;
    return await db.insert('marcadores', marcador.toMap());
  }

  Future<List<Marcador>> obtenerMarcadores(String pdfId) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'marcadores',
      where: 'pdf_id = ?',
      whereArgs: [pdfId],
      orderBy: 'pagina ASC',
    );
    return List.generate(maps.length, (i) => Marcador.fromMap(maps[i]));
  }

  Future<Marcador?> obtenerMarcadorEnPagina(String pdfId, int pagina) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'marcadores',
      where: 'pdf_id = ? AND pagina = ?',
      whereArgs: [pdfId, pagina],
    );
    if (maps.isNotEmpty) {
      return Marcador.fromMap(maps.first);
    }
    return null;
  }

  Future<int> eliminarMarcador(int id) async {
    Database db = await database;
    return await db.delete(
      'marcadores',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> actualizarMarcador(Marcador marcador) async {
    Database db = await database;
    return await db.update(
      'marcadores',
      marcador.toMap(),
      where: 'id = ?',
      whereArgs: [marcador.id],
    );
  }

  // ========== ESTADÍSTICAS ==========
  Future<Map<String, dynamic>> obtenerEstadisticas() async {
    Database db = await database;

    final totalLibros = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM libros')) ??
        0;

    final totalAnotaciones = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM anotaciones')) ??
        0;

    final totalMarcadores = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM marcadores')) ??
        0;

    final totalPaginasLeidas = Sqflite.firstIntValue(
            await db.rawQuery('SELECT SUM(pagina_actual) FROM libros')) ??
        0;

    return {
      'totalLibros': totalLibros,
      'totalAnotaciones': totalAnotaciones,
      'totalMarcadores': totalMarcadores,
      'totalPaginasLeidas': totalPaginasLeidas,
    };
  }
}
