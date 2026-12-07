import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/location_record.dart';

/// 本地位置台账。表结构与 traceapk@v1 一致，保持数据格式兼容。
class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    _database ??= await _initDB('location_tracker.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    return openDatabase(
      join(dbPath, filePath),
      version: 1,
      onCreate: _createDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL
      )
    ''');
  }

  Future<LocationRecord> create(LocationRecord record) async {
    final db = await database;
    final id = await db.insert('records', record.toMap());
    return LocationRecord(
      id: id,
      timestamp: record.timestamp,
      latitude: record.latitude,
      longitude: record.longitude,
    );
  }

  Future<List<LocationRecord>> getRecentRecords({int limit = 10}) async {
    final db = await database;
    final rows = await db.query(
      'records',
      orderBy: 'timestamp DESC, id DESC',
      limit: limit,
    );
    return rows.map(LocationRecord.fromMap).toList();
  }

  Future<List<LocationRecord>> getRecordsByDate(DateTime date) async {
    final db = await database;
    final day = _dateKey(date);
    final rows = await db.query(
      'records',
      where: 'substr(timestamp, 1, 10) = ?',
      whereArgs: [day],
      orderBy: 'timestamp DESC, id DESC',
    );
    return rows.map(LocationRecord.fromMap).toList();
  }

  Future<int> clearAll() async {
    final db = await database;
    return db.delete('records');
  }

  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
