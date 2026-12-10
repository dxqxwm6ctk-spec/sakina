import '../models/dhikr_models.dart';

/// Abstract storage contract for Dhikr Bank.
/// Local SQLite implements this today; future cloud sync can wrap or extend it
/// without rewriting UI or state logic.
abstract class DhikrRepository {
  Future<void> init();

  Future<List<DhikrType>> getTypes({bool includeArchived = true});

  Future<void> upsertType(DhikrType type);

  Future<void> setArchived(String dhikrId, bool archived);

  Future<List<DhikrEntry>> getEntries({
    String? dhikrId,
    DhikrSource? source,
    int? limit,
    int? offset,
  });

  Future<DhikrEntry> addEntry(DhikrEntry entry);

  Future<void> incrementEntryCount(String entryId, int delta, DateTime updatedAt);

  Future<void> updateEntry(DhikrEntry entry);

  Future<void> deleteEntry(String entryId);

  Future<Map<String, DhikrBalance>> getBalances(DateTime now);

  Future<List<DhikrPeriodStat>> getMonthlyStats(int year);

  Future<List<DhikrPeriodStat>> getYearlyStats();

  Future<DhikrBankBackup> exportBackup();

  Future<void> importBackup(DhikrBankBackup backup, {bool replace = false});

  Future<void> close();
}
