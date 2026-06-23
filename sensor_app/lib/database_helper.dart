import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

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
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'sensor_data.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE readings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            temp REAL NOT NULL,
            hum REAL NOT NULL,
            recorded_at TEXT NOT NULL
          )
        ''');
      },
    );
  }

  Future<int> insertReading(double temp, double hum, DateTime time) async {
    final db = await database;
    return await db.insert('readings', {
      'temp': temp,
      'hum': hum,
      'recorded_at': time.toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getReadings({int? limit}) async {
    final db = await database;
    return await db.query(
      'readings',
      orderBy: 'id DESC',
      limit: limit,
    );
  }

  Future<List<Map<String, dynamic>>> getReadingsBetween(
    DateTime from, DateTime to,
  ) async {
    final db = await database;
    return await db.query(
      'readings',
      where: 'recorded_at >= ? AND recorded_at <= ?',
      whereArgs: [from.toIso8601String(), to.toIso8601String()],
      orderBy: 'id DESC',
    );
  }

  Future<int> getReadingCount() async {
    final db = await database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM readings');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> trimOldReadings(int keepCount) async {
    final db = await database;
    await db.rawDelete(
      'DELETE FROM readings WHERE id NOT IN (SELECT id FROM readings ORDER BY id DESC LIMIT ?)',
      [keepCount],
    );
  }
}
