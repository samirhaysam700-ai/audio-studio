import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/entities/transcript_record.dart';

class HistoryRepository {
  Database? _db;

  Future<Database> _database() async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'audio_studio_history.db');
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE transcriptions (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            audio_path TEXT NOT NULL,
            engine_id TEXT NOT NULL,
            model_id TEXT NOT NULL,
            model_display_name TEXT NOT NULL,
            detected_language TEXT NOT NULL,
            audio_duration_ms INTEGER NOT NULL,
            processing_time_ms INTEGER NOT NULL,
            full_text TEXT NOT NULL,
            segments_json TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_transcriptions_created ON transcriptions(created_at DESC)',
        );
      },
    );
    return _db!;
  }

  Future<void> save(TranscriptRecord record) async {
    final db = await _database();
    await db.insert(
      'transcriptions',
      record.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> update(TranscriptRecord record) async {
    final db = await _database();
    await db.update(
      'transcriptions',
      record.toDbMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  Future<void> delete(String id) async {
    final db = await _database();
    await db.delete(
      'transcriptions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<TranscriptRecord>> getAll({String query = ''}) async {
    final db = await _database();
    final trimmed = query.trim();
    List<Map<String, dynamic>> rows;
    if (trimmed.isEmpty) {
      rows = await db.query(
        'transcriptions',
        orderBy: 'created_at DESC',
      );
    } else {
      final like = '%$trimmed%';
      rows = await db.query(
        'transcriptions',
        where:
            'title LIKE ? OR full_text LIKE ? OR model_display_name LIKE ?',
        whereArgs: [like, like, like],
        orderBy: 'created_at DESC',
      );
    }
    return rows.map(TranscriptRecord.fromDbMap).toList();
  }
}
