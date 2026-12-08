import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/location_record.dart';

/// 本地断连台账。v2 增加设备快照与定位来源，兼容 v1 旧库。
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
      version: 2,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        devices_json TEXT NOT NULL DEFAULT '',
        location_source TEXT NOT NULL DEFAULT 'gps',
        position_time TEXT
      )
    ''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _addColumnIfMissing(db, "ALTER TABLE records ADD COLUMN devices_json TEXT NOT NULL DEFAULT ''");
      await _addColumnIfMissing(db, "ALTER TABLE records ADD COLUMN location_source TEXT NOT NULL DEFAULT 'gps'");
      await _addColumnIfMissing(db, 'ALTER TABLE records ADD COLUMN position_time TEXT');
    }
  }

  Future<void> _addColumnIfMissing(Database db, String sql) async {
    try {
      await db.execute(sql);
    } on DatabaseException catch (e) {
      if (!e.isDuplicateColumnError()) rethrow;
    }
  }

  Future<LocationRecord> create(LocationRecord record) async {
    final db = await database;
    final id = await db.insert('records', record.toMap()..remove('id'));
    return LocationRecord(
      id: id,
      timestamp: record.timestamp,
      latitude: record.latitude,
      longitude: record.longitude,
      devicesJson: record.devicesJson,
      locationSource: record.locationSource,
      positionTime: record.positionTime,
    );
  }

  /// 先用缓存位置落库，拿到新定位后原地更新同一条记录。
  Future<void> updatePosition(
    int id, {
    required double latitude,
    required double longitude,
    required String positionTime,
    required String source,
  }) async {
    final db = await database;
    await db.update(
      'records',
      {
        'latitude': latitude,
        'longitude': longitude,
        'position_time': positionTime,
        'location_source': source,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LocationRecord>> getRecentRecords({int limit = 100}) async {
    final db = await database;
    final rows = await db.query(
      'records',
      orderBy: 'timestamp DESC, id DESC',
      limit: limit,
    );
    return rows.map(LocationRecord.fromMap).toList();
  }

  /// 全部历史记录，供设备档案聚合使用。
  /// 常规列表只看最近 100 条，但档案必须覆盖历史日期。
  Future<List<LocationRecord>> getAllRecords() async {
    final db = await database;
    final rows = await db.query(
      'records',
      orderBy: 'timestamp DESC, id DESC',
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
