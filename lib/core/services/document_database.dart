import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../models/scanned_document.dart';

class DocumentDatabase {
  static const _dbName = 'docsnap_v1.db';
  static const _table = 'documents';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, _dbName);
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            pdf_path TEXT NOT NULL,
            thumbnail_path TEXT NOT NULL,
            page_count INTEGER NOT NULL,
            size_bytes INTEGER NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_documents_updated ON $_table (updated_at DESC)',
        );
      },
    );
    return _db!;
  }

  Future<List<ScannedDocument>> getAll({String? query}) async {
    final db = await database;
    final trimmed = query?.trim() ?? '';
    final rows = trimmed.isEmpty
        ? await db.query(_table, orderBy: 'updated_at DESC')
        : await db.query(
            _table,
            where: 'LOWER(title) LIKE ?',
            whereArgs: ['%${trimmed.toLowerCase()}%'],
            orderBy: 'updated_at DESC',
          );
    return rows.map(ScannedDocument.fromMap).toList();
  }

  Future<void> insert(ScannedDocument doc) async {
    final db = await database;
    await db.insert(_table, doc.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> rename(String id, String newTitle) async {
    final db = await database;
    await db.update(
      _table,
      {
        'title': newTitle.trim(),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(ScannedDocument doc) async {
    final db = await database;
    await db.delete(_table, where: 'id = ?', whereArgs: [doc.id]);
    await _safeDeleteFile(doc.pdfPath);
    await _safeDeleteFile(doc.thumbnailPath);
  }

  Future<void> _safeDeleteFile(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }
}
