import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/features/dhikr_bank/data/sqlite_dhikr_repository.dart';
import 'package:sakina/features/dhikr_bank/models/dhikr_models.dart';
import 'package:sakina/features/dhikr_bank/state/dhikr_bank_state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<DhikrBankState> createState() async {
    final repo = SqliteDhikrRepository(
      factory: databaseFactoryFfi,
      dbPath: inMemoryDatabasePath,
    );
    final state = DhikrBankState(repository: repo);
    await state.init();
    return state;
  }

  group('Dhikr Bank (SQLite Local-First)', () {
    test('seeds default dhikr types', () async {
      final bank = await createState();
      addTearDown(bank.dispose);

      expect(bank.activeTypes.length, greaterThanOrEqualTo(4));
      expect(bank.typeOf('istighfar')?.name, 'الاستغفار');
      expect(bank.typeOf('tasbeeh')?.name, 'التسبيح');
      expect(bank.typeOf('tahmid')?.name, 'الحمد');
      expect(bank.typeOf('takbir')?.name, 'التكبير');
      expect(bank.grandTotalLifetime, 0);
    });

    test('tasbeeh taps strictly update ONLY the selected dhikr', () async {
      final bank = await createState();
      addTearDown(bank.dispose);

      // Select Istighfar and tap 3 times
      bank.selectDhikr('istighfar');
      await bank.recordTasbeehTap('istighfar');
      await bank.recordTasbeehTap('istighfar');
      await bank.recordTasbeehTap('istighfar');

      // Switch to Tasbeeh (سبحان الله) and tap 2 times
      bank.selectDhikr('tasbeeh');
      await bank.recordTasbeehTap('tasbeeh');
      await bank.recordTasbeehTap('tasbeeh');
      await bank.flush();

      // Reload from DB to verify persistence
      await bank.refresh();

      expect(bank.balanceOf('istighfar').lifetime, 3);
      expect(bank.balanceOf('tasbeeh').lifetime, 2);
      expect(bank.balanceOf('tahmid').lifetime, 0);
      expect(bank.grandTotalLifetime, 5);

      // Operations log has 2 separate session entries (one per dhikr)
      expect(bank.entries.length, 2);
      expect(bank.entries.any((e) => e.dhikrId == 'istighfar' && e.count == 3 && e.source == DhikrSource.tasbeeh), isTrue);
      expect(bank.entries.any((e) => e.dhikrId == 'tasbeeh' && e.count == 2 && e.source == DhikrSource.tasbeeh), isTrue);
    });

    test('lifetime balance never resets across days/months while day/month filters accurately', () async {
      final bank = await createState();
      addTearDown(bank.dispose);

      final now = DateTime.now();
      final lastMonth = DateTime(now.year, now.month == 1 ? 12 : now.month - 1, 10);
      final lastYear = DateTime(now.year - 1, 5, 15);

      await bank.addManualEntry(dhikrId: 'istighfar', count: 250, recordedAt: now);
      await bank.addManualEntry(dhikrId: 'istighfar', count: 4000, recordedAt: lastMonth);
      await bank.addManualEntry(dhikrId: 'istighfar', count: 10000, recordedAt: lastYear);

      final bal = bank.balanceOf('istighfar');
      expect(bal.lifetime, 14250);
      expect(bal.today, 250);
      if (lastMonth.year == now.year) {
        expect(bal.thisMonth, 250);
        expect(bal.thisYear, 4250);
      }
      expect(bank.yearlyStats.length, greaterThanOrEqualTo(2));
    });

    test('custom dhikr creation, editing, and archiving preserve history', () async {
      final bank = await createState();
      addTearDown(bank.dispose);

      final custom = await bank.addCustomDhikr(
        name: 'الحوقلة',
        text: 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
      );
      expect(custom.isCustom, isTrue);

      await bank.addManualEntry(dhikrId: custom.id, count: 500);
      expect(bank.balanceOf(custom.id).lifetime, 500);

      // Edit custom dhikr name
      await bank.updateDhikr(
        custom.id,
        name: 'كنز الجنة',
        text: 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
      );
      expect(bank.typeOf(custom.id)?.name, 'كنز الجنة');
      expect(bank.balanceOf(custom.id).lifetime, 500);

      // Archive without deleting history
      await bank.setArchived(custom.id, true);
      expect(bank.activeTypes.any((t) => t.id == custom.id), isFalse);
      expect(bank.archivedTypes.any((t) => t.id == custom.id), isTrue);
      expect(bank.balanceOf(custom.id).lifetime, 500);
      expect(bank.grandTotalLifetime, 500);
    });

    test('correcting or deleting an entry updates balances and backup restores cleanly', () async {
      final bank = await createState();
      addTearDown(bank.dispose);

      await bank.addManualEntry(dhikrId: 'takbir', count: 500, note: 'خطأ');
      final entry = bank.entries.first;
      expect(bank.balanceOf('takbir').lifetime, 500);

      // Correct count from 500 to 100
      await bank.updateEntry(entry.copyWith(count: 100));
      expect(bank.balanceOf('takbir').lifetime, 100);

      // Export backup
      final backupJson = await bank.exportBackupJson();

      // Delete entry
      await bank.deleteEntry(entry.id);
      expect(bank.balanceOf('takbir').lifetime, 0);

      // Restore backup
      await bank.importBackupJson(backupJson, replace: true);
      expect(bank.balanceOf('takbir').lifetime, 100);
    });
  });
}
