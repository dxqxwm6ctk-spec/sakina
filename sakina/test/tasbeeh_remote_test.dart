import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/features/dhikr_bank/data/sqlite_dhikr_repository.dart';
import 'package:sakina/features/dhikr_bank/state/dhikr_bank_state.dart';
import 'package:sakina/services/tasbeeh_remote.dart';
import 'package:sakina/state/app_state.dart';
import 'package:sakina/state/worship_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('presses made outside the app are counted once each', () async {
    SharedPreferences.setMockInitialValues({});
    await initPrefs();
    final bank = DhikrBankState(repository: SqliteDhikrRepository(factory: databaseFactoryFfi, dbPath: inMemoryDatabasePath));
    await bank.init();
    addTearDown(bank.dispose);
    final w = WorshipState();
    final id = bank.selectedDhikr.id;

    await TasbeehRemote.apply(40, w, bank);
    expect((w.cycles, w.count, w.today), (1, 7, 40));
    expect(bank.balanceOf(id).today, 40);

    await TasbeehRemote.apply(40, w, bank); // nothing new
    expect(w.today, 40);
    await TasbeehRemote.apply(43, w, bank);
    expect(w.today, 43);
    expect(bank.balanceOf(id).lifetime, 43);
    expect(bank.entries.length, 1);

    await TasbeehRemote.apply(2, w, bank); // the app was installed afresh
    expect(w.today, 43);
    await TasbeehRemote.apply(3, w, bank);
    expect(w.today, 44);
  });
}
