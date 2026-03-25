import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/clip_search_entry.dart';

class SearchDatabaseService {
  static Database? _database;
  static const String tableName = 'search_entries';

  // Singleton pattern
  SearchDatabaseService._privateConstructor();
  static final SearchDatabaseService instance = SearchDatabaseService._privateConstructor();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }

  Future<Database> _initDB() async {
    String path = join(await getDatabasesPath(), 'search_database.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $tableName(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            clipId TEXT NOT NULL,
            text TEXT NOT NULL,
            timestamp REAL NOT NULL
          )
        ''');
      },
    );
  }

  Future<void> insertEntries(List<ClipSearchEntry> entries) async {
    final db = await database;
    Batch batch = db.batch();
    for (var entry in entries) {
      batch.insert(tableName, entry.toMap());
    }
    await batch.commit(noResult: true);
  }

  Future<List<ClipSearchEntry>> search(String clipId, String query) async {
    final db = await database;
    final tokens = query.trim().split(RegExp(r'\s+'));
    final whereClause = StringBuffer();
    final whereArgs = <dynamic>[];
    
    if (clipId.isNotEmpty) {
      whereClause.write('clipId = ?');
      whereArgs.add(clipId);
    } else {
      whereClause.write('1=1'); // Global search
    }
    
    for (var token in tokens) {
      whereClause.write(' AND text LIKE ?');
      whereArgs.add('%$token%');
    }

    final List<Map<String, dynamic>> maps = await db.query(
      tableName,
      where: whereClause.toString(),
      whereArgs: whereArgs,
      orderBy: 'timestamp ASC',
    );
    return List.generate(maps.length, (i) => ClipSearchEntry.fromMap(maps[i]));
  }
}
