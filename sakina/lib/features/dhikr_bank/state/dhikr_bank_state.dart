import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../state/app_state.dart';
import '../data/dhikr_repository.dart';
import '../data/sqlite_dhikr_repository.dart';
import '../models/dhikr_models.dart';

class DhikrBankState extends ChangeNotifier {
  DhikrBankState({DhikrRepository? repository})
      : _repo = repository ?? SqliteDhikrRepository();

  final DhikrRepository _repo;

  bool initialized = false;
  bool loading = false;

  List<DhikrType> allTypes = [];
  Map<String, DhikrBalance> balances = {};
  List<DhikrEntry> entries = [];
  List<DhikrPeriodStat> monthlyStats = [];
  List<DhikrPeriodStat> yearlyStats = [];

  String _selectedDhikrId = 'istighfar';
  String get selectedDhikrId => _selectedDhikrId;

  // Serializes rapid tasbeeh SQLite writes so no tap is dropped or duplicated.
  Future<void> _writeQueue = Future.value();
  String? _activeTasbeehEntryId;
  String? _activeTasbeehDhikrId;
  String? _activeTasbeehDayKey;
  int _idCounter = 0;

  List<DhikrType> get activeTypes =>
      allTypes.where((t) => !t.isArchived).toList(growable: false);

  List<DhikrType> get archivedTypes =>
      allTypes.where((t) => t.isArchived).toList(growable: false);

  DhikrType? typeOf(String id) {
    for (final t in allTypes) {
      if (t.id == id) return t;
    }
    return null;
  }

  DhikrType get selectedDhikr {
    final found = typeOf(_selectedDhikrId);
    if (found != null && !found.isArchived) return found;
    final active = activeTypes;
    if (active.isNotEmpty) return active.first;
    if (allTypes.isNotEmpty) return allTypes.first;
    final now = DateTime.now();
    return DhikrType(
      id: 'istighfar',
      name: 'الاستغفار',
      text: 'أَسْتَغْفِرُ اللَّهَ',
      category: DhikrCategory.istighfar,
      isCustom: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  DhikrBalance balanceOf(String dhikrId) =>
      balances[dhikrId] ?? DhikrBalance(dhikrId: dhikrId);

  int get grandTotalLifetime =>
      balances.values.fold(0, (sum, b) => sum + b.lifetime);

  int get grandTotalToday =>
      balances.values.fold(0, (sum, b) => sum + b.today);

  int get grandTotalMonth =>
      balances.values.fold(0, (sum, b) => sum + b.thisMonth);

  int get grandTotalYear =>
      balances.values.fold(0, (sum, b) => sum + b.thisYear);

  String _nextId(String prefix) {
    _idCounter = (_idCounter + 1) % 100000;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
  }

  Future<void> init() async {
    if (initialized || loading) return;
    loading = true;
    try {
      await _repo.init();
      try {
        final savedId = prefs.getString('dhikrBankSelectedId');
        if (savedId != null && savedId.isNotEmpty) {
          _selectedDhikrId = savedId;
        }
      } catch (_) {
        // prefs may not be initialized in isolated unit tests
      }
      await refresh();
      if (typeOf(_selectedDhikrId) == null || typeOf(_selectedDhikrId)!.isArchived) {
        final active = activeTypes;
        if (active.isNotEmpty) {
          _selectedDhikrId = active.first.id;
        }
      }
      initialized = true;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refresh({int? statsYear}) async {
    final now = DateTime.now();
    allTypes = await _repo.getTypes(includeArchived: true);
    balances = await _repo.getBalances(now);
    entries = await _repo.getEntries(limit: 250);
    monthlyStats = await _repo.getMonthlyStats(statsYear ?? now.year);
    yearlyStats = await _repo.getYearlyStats();
    notifyListeners();
  }

  void selectDhikr(String dhikrId) {
    if (_selectedDhikrId == dhikrId) return;
    _selectedDhikrId = dhikrId;
    resetTasbeehSession();
    try {
      prefs.setString('dhikrBankSelectedId', dhikrId);
    } catch (_) {}
    notifyListeners();
  }

  void resetTasbeehSession() {
    _activeTasbeehEntryId = null;
    _activeTasbeehDhikrId = null;
    _activeTasbeehDayKey = null;
  }

  /// Records a single tasbeeh tap strictly for [dhikrId].
  /// Updates in-memory balances immediately and persists atomically to SQLite.
  Future<void> recordTasbeehTap(String dhikrId) {
    final now = DateTime.now();
    final today = dhikrDayKey(now);

    // 1. Update in-memory balance for ONLY this dhikrId.
    final cur = balanceOf(dhikrId);
    balances[dhikrId] = DhikrBalance(
      dhikrId: dhikrId,
      lifetime: cur.lifetime + 1,
      today: cur.today + 1,
      thisMonth: cur.thisMonth + 1,
      thisYear: cur.thisYear + 1,
    );

    final sameSession = _activeTasbeehEntryId != null &&
        _activeTasbeehDhikrId == dhikrId &&
        _activeTasbeehDayKey == today;

    if (sameSession) {
      final entryId = _activeTasbeehEntryId!;
      final idx = entries.indexWhere((e) => e.id == entryId);
      if (idx != -1) {
        entries[idx] = entries[idx].copyWith(
          count: entries[idx].count + 1,
          updatedAt: now,
        );
      }
      notifyListeners();
      _writeQueue = _writeQueue.then((_) async {
        await _repo.incrementEntryCount(entryId, 1, now);
      });
    } else {
      final entryId = _nextId('tsb');
      _activeTasbeehEntryId = entryId;
      _activeTasbeehDhikrId = dhikrId;
      _activeTasbeehDayKey = today;

      final entry = DhikrEntry(
        id: entryId,
        dhikrId: dhikrId,
        count: 1,
        source: DhikrSource.tasbeeh,
        recordedAt: now,
        dayKey: today,
        monthKey: dhikrMonthKey(now),
        yearKey: dhikrYearKey(now),
        createdAt: now,
        updatedAt: now,
      );
      entries.insert(0, entry);
      notifyListeners();
      _writeQueue = _writeQueue.then((_) async {
        await _repo.addEntry(entry);
      });
    }
    return _writeQueue;
  }

  Future<void> addManualEntry({
    required String dhikrId,
    required int count,
    DateTime? recordedAt,
    String? note,
  }) async {
    if (count <= 0) return;
    final rec = recordedAt ?? DateTime.now();
    final now = DateTime.now();
    final entry = DhikrEntry(
      id: _nextId('man'),
      dhikrId: dhikrId,
      count: count,
      source: DhikrSource.manual,
      recordedAt: rec,
      dayKey: dhikrDayKey(rec),
      monthKey: dhikrMonthKey(rec),
      yearKey: dhikrYearKey(rec),
      note: (note != null && note.trim().isNotEmpty) ? note.trim() : null,
      createdAt: now,
      updatedAt: now,
    );
    await _writeQueue;
    await _repo.addEntry(entry);
    await refresh();
  }

  Future<DhikrType> addCustomDhikr({
    required String name,
    required String text,
    DhikrCategory category = DhikrCategory.custom,
  }) async {
    final now = DateTime.now();
    final maxSort = allTypes.fold<int>(0, (m, t) => t.sortOrder > m ? t.sortOrder : m);
    final created = DhikrType(
      id: _nextId('dhk'),
      name: name.trim(),
      text: text.trim().isEmpty ? name.trim() : text.trim(),
      category: category,
      isCustom: true,
      sortOrder: maxSort + 1,
      createdAt: now,
      updatedAt: now,
    );
    await _repo.upsertType(created);
    await refresh();
    return created;
  }

  Future<void> updateDhikr(
    String id, {
    required String name,
    required String text,
    DhikrCategory? category,
  }) async {
    final existing = typeOf(id);
    if (existing == null) return;
    final updated = existing.copyWith(
      name: name.trim(),
      text: text.trim().isEmpty ? name.trim() : text.trim(),
      category: category,
      updatedAt: DateTime.now(),
    );
    await _repo.upsertType(updated);
    await refresh();
  }

  Future<void> setArchived(String id, bool archived) async {
    await _repo.setArchived(id, archived);
    if (archived && _selectedDhikrId == id) {
      resetTasbeehSession();
    }
    await refresh();
    if (archived && _selectedDhikrId == id) {
      final active = activeTypes;
      if (active.isNotEmpty) {
        selectDhikr(active.first.id);
      }
    }
  }

  Future<void> updateEntry(DhikrEntry updated) async {
    await _writeQueue;
    await _repo.updateEntry(updated.copyWith(updatedAt: DateTime.now()));
    resetTasbeehSession();
    await refresh();
  }

  Future<void> deleteEntry(String entryId) async {
    await _writeQueue;
    if (_activeTasbeehEntryId == entryId) {
      resetTasbeehSession();
    }
    await _repo.deleteEntry(entryId);
    await refresh();
  }

  Future<String> exportBackupJson() async {
    await _writeQueue;
    final backup = await _repo.exportBackup();
    return jsonEncode(backup.toJson());
  }

  Future<void> importBackupJson(String rawJson, {bool replace = false}) async {
    await _writeQueue;
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final backup = DhikrBankBackup.fromJson(Map<String, Object?>.from(decoded));
    resetTasbeehSession();
    await _repo.importBackup(backup, replace: replace);
    await refresh();
  }

  Future<void> flush() => _writeQueue;

  @override
  void dispose() {
    _repo.close();
    super.dispose();
  }
}
