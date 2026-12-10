import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/dhikr_models.dart';
import 'dhikr_repository.dart';

class SqliteDhikrRepository implements DhikrRepository {
  SqliteDhikrRepository({
    DatabaseFactory? factory,
    this.dbPath,
  }) : _factory = factory ?? databaseFactory;

  final DatabaseFactory _factory;
  final String? dbPath;
  Database? _db;

  static const _dbName = 'sakina_dhikr_bank.db';
  static const _version = 1;

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('SqliteDhikrRepository.init() must be called first.');
    }
    return db;
  }

  @override
  Future<void> init() async {
    if (_db != null) return;
    final path = dbPath ?? p.join(await _factory.getDatabasesPath(), _dbName);
    _db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
          await _seedDefaults(db);
        },
      ),
    );
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE dhikr_types (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        text TEXT NOT NULL,
        category TEXT NOT NULL,
        is_custom INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE dhikr_entries (
        id TEXT PRIMARY KEY,
        dhikr_id TEXT NOT NULL,
        count INTEGER NOT NULL,
        source TEXT NOT NULL,
        recorded_at INTEGER NOT NULL,
        day_key TEXT NOT NULL,
        month_key TEXT NOT NULL,
        year_key TEXT NOT NULL,
        note TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        FOREIGN KEY (dhikr_id) REFERENCES dhikr_types(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('CREATE INDEX idx_entries_dhikr ON dhikr_entries(dhikr_id)');
    await db.execute('CREATE INDEX idx_entries_day ON dhikr_entries(day_key)');
    await db.execute('CREATE INDEX idx_entries_month ON dhikr_entries(month_key)');
    await db.execute('CREATE INDEX idx_entries_year ON dhikr_entries(year_key)');
    await db.execute('CREATE INDEX idx_entries_recorded ON dhikr_entries(recorded_at DESC)');
  }

  Future<void> _seedDefaults(Database db) async {
    final now = DateTime.now();
    final defaults = [
      DhikrType(
        id: 'istighfar',
        name: 'الاستغفار',
        text: 'أَسْتَغْفِرُ اللَّهَ',
        category: DhikrCategory.istighfar,
        isCustom: false,
        sortOrder: 0,
        createdAt: now,
        updatedAt: now,
      ),
      DhikrType(
        id: 'tasbeeh',
        name: 'التسبيح',
        text: 'سُبْحَانَ اللَّهِ',
        category: DhikrCategory.tasbeeh,
        isCustom: false,
        sortOrder: 1,
        createdAt: now,
        updatedAt: now,
      ),
      DhikrType(
        id: 'tahmid',
        name: 'الحمد',
        text: 'الْحَمْدُ لِلَّهِ',
        category: DhikrCategory.tahmid,
        isCustom: false,
        sortOrder: 2,
        createdAt: now,
        updatedAt: now,
      ),
      DhikrType(
        id: 'takbir',
        name: 'التكبير',
        text: 'اللَّهُ أَكْبَرُ',
        category: DhikrCategory.takbir,
        isCustom: false,
        sortOrder: 3,
        createdAt: now,
        updatedAt: now,
      ),
      DhikrType(
        id: 'tahlil',
        name: 'التهليل',
        text: 'لَا إِلَٰهَ إِلَّا اللَّهُ',
        category: DhikrCategory.tahlil,
        isCustom: false,
        sortOrder: 4,
        createdAt: now,
        updatedAt: now,
      ),
      DhikrType(
        id: 'salawat',
        name: 'الصلاة على النبي',
        text: 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ',
        category: DhikrCategory.salawat,
        isCustom: false,
        sortOrder: 5,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final batch = db.batch();
    for (final d in defaults) {
      batch.insert('dhikr_types', d.toMap(), conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<List<DhikrType>> getTypes({bool includeArchived = true}) async {
    final rows = await _database.query(
      'dhikr_types',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return [for (final r in rows) DhikrType.fromMap(r)];
  }

  @override
  Future<void> upsertType(DhikrType type) async {
    final map = type.toMap();
    final updated = await _database.update(
      'dhikr_types',
      map,
      where: 'id = ?',
      whereArgs: [type.id],
    );
    if (updated == 0) {
      await _database.insert('dhikr_types', map);
    }
  }

  @override
  Future<void> setArchived(String dhikrId, bool archived) async {
    await _database.update(
      'dhikr_types',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [dhikrId],
    );
  }

  @override
  Future<List<DhikrEntry>> getEntries({
    String? dhikrId,
    DhikrSource? source,
    int? limit,
    int? offset,
  }) async {
    final whereParts = <String>[];
    final args = <Object?>[];
    if (dhikrId != null) {
      whereParts.add('dhikr_id = ?');
      args.add(dhikrId);
    }
    if (source != null) {
      whereParts.add('source = ?');
      args.add(source.code);
    }
    final rows = await _database.query(
      'dhikr_entries',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'recorded_at DESC, created_at DESC',
      limit: limit,
      offset: offset,
    );
    return [for (final r in rows) DhikrEntry.fromMap(r)];
  }

  @override
  Future<DhikrEntry> addEntry(DhikrEntry entry) async {
    await _database.insert(
      'dhikr_entries',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return entry;
  }

  @override
  Future<void> incrementEntryCount(String entryId, int delta, DateTime updatedAt) async {
    await _database.rawUpdate(
      'UPDATE dhikr_entries SET count = count + ?, updated_at = ? WHERE id = ?',
      [delta, updatedAt.millisecondsSinceEpoch, entryId],
    );
  }

  @override
  Future<void> updateEntry(DhikrEntry entry) async {
    await _database.update(
      'dhikr_entries',
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  @override
  Future<void> deleteEntry(String entryId) async {
    await _database.delete(
      'dhikr_entries',
      where: 'id = ?',
      whereArgs: [entryId],
    );
  }

  @override
  Future<Map<String, DhikrBalance>> getBalances(DateTime now) async {
    final day = dhikrDayKey(now);
    final month = dhikrMonthKey(now);
    final year = dhikrYearKey(now);

    final rows = await _database.rawQuery('''
      SELECT
        t.id AS dhikr_id,
        COALESCE(SUM(e.count), 0) AS lifetime_total,
        COALESCE(SUM(CASE WHEN e.day_key = ? THEN e.count ELSE 0 END), 0) AS today_total,
        COALESCE(SUM(CASE WHEN e.month_key = ? THEN e.count ELSE 0 END), 0) AS month_total,
        COALESCE(SUM(CASE WHEN e.year_key = ? THEN e.count ELSE 0 END), 0) AS year_total
      FROM dhikr_types t
      LEFT JOIN dhikr_entries e ON e.dhikr_id = t.id
      GROUP BY t.id
    ''', [day, month, year]);

    final out = <String, DhikrBalance>{};
    for (final r in rows) {
      final id = r['dhikr_id'] as String;
      out[id] = DhikrBalance(
        dhikrId: id,
        lifetime: (r['lifetime_total'] as num?)?.toInt() ?? 0,
        today: (r['today_total'] as num?)?.toInt() ?? 0,
        thisMonth: (r['month_total'] as num?)?.toInt() ?? 0,
        thisYear: (r['year_total'] as num?)?.toInt() ?? 0,
      );
    }
    return out;
  }

  @override
  Future<List<DhikrPeriodStat>> getMonthlyStats(int year) async {
    final y = year.toString().padLeft(4, '0');
    final rows = await _database.rawQuery('''
      SELECT month_key, dhikr_id, COALESCE(SUM(count), 0) AS total
      FROM dhikr_entries
      WHERE year_key = ?
      GROUP BY month_key, dhikr_id
      ORDER BY month_key DESC
    ''', [y]);
    return _groupPeriodRows(rows, 'month_key');
  }

  @override
  Future<List<DhikrPeriodStat>> getYearlyStats() async {
    final rows = await _database.rawQuery('''
      SELECT year_key, dhikr_id, COALESCE(SUM(count), 0) AS total
      FROM dhikr_entries
      GROUP BY year_key, dhikr_id
      ORDER BY year_key DESC
    ''');
    return _groupPeriodRows(rows, 'year_key');
  }

  List<DhikrPeriodStat> _groupPeriodRows(List<Map<String, Object?>> rows, String keyCol) {
    final grouped = <String, Map<String, int>>{};
    for (final r in rows) {
      final period = r[keyCol] as String;
      final dhikrId = r['dhikr_id'] as String;
      final total = (r['total'] as num?)?.toInt() ?? 0;
      (grouped[period] ??= {})[dhikrId] = total;
    }
    return [
      for (final e in grouped.entries)
        DhikrPeriodStat(
          periodKey: e.key,
          total: e.value.values.fold(0, (a, b) => a + b),
          byDhikr: e.value,
        ),
    ];
  }

  @override
  Future<DhikrBankBackup> exportBackup() async {
    final types = await getTypes(includeArchived: true);
    final entries = await getEntries();
    return DhikrBankBackup(
      exportedAt: DateTime.now(),
      types: types,
      entries: entries,
    );
  }

  @override
  Future<void> importBackup(DhikrBankBackup backup, {bool replace = false}) async {
    await _database.transaction((txn) async {
      if (replace) {
        await txn.delete('dhikr_entries');
        await txn.delete('dhikr_types');
      }
      for (final t in backup.types) {
        await txn.insert('dhikr_types', t.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final e in backup.entries) {
        await txn.insert('dhikr_entries', e.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
