import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:talangin/app/app.dart';
import 'package:talangin/core/database/app_database.dart';
import 'package:talangin/core/database/local_seed_service.dart';
import 'package:talangin/core/network/sync_engine.dart';
import 'package:talangin/features/profiles/viewmodels/app_preferences_viewmodel.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'Add expense with payer excluded updates balances & partial settlement works in UI',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      SharedPreferences.setMockInitialValues({
        'talangin_onboarding_seen': true,
        'talangin_tutorial_seen': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());
      await LocalSeedService.seedBlueprintWorkspace(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const TalanginApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Add Expense screen
      final addBtn = find.text('Tambah pengeluaran');
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.text('Dibayar oleh'), findsOneWidget);
      expect(find.text('Ditanggung oleh'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Nama pengeluaran'),
        'Oleh-oleh',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Nominal'),
        '100000',
      );
      await tester.pumpAndSettle();

      // Uncheck Andi Pratama (payer) so payer is excluded from participants
      final andiCheckbox = find.byType(Checkbox).first;
      await tester.ensureVisible(andiCheckbox);
      await tester.tap(andiCheckbox);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Pembayar tidak ikut menanggung biaya ini'),
        findsOneWidget,
      );

      final saveBtn = find.text('Simpan pengeluaran');
      await tester.scrollUntilVisible(
        saveBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Total group expense increases from Rp560.000 to Rp660.000
      expect(find.text('Rp660.000'), findsOneWidget);
      // Andi paid +100.000 without sharing -> net balance +60.000 + 100.000 = +160.000
      expect(find.text('+Rp160.000'), findsOneWidget);

      // Navigate to Ringkasan saldo and verify traceability view
      final traceBtn = find.text('Telusuri saldo');
      await tester.scrollUntilVisible(
        traceBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(traceBtn);
      await tester.pumpAndSettle();
      expect(find.text('Ringkasan saldo'), findsOneWidget);
      expect(find.text('Berhak menerima'), findsOneWidget);

      // Navigate to Pelunasan and verify manual X -> Y transfer + Per individu mode
      await tester.tap(find.text('Pelunasan'));
      await tester.pumpAndSettle();
      expect(find.text('Penyelesaian pembayaran'), findsOneWidget);
      expect(find.text('Catat bayar antar anggota (X → Y)'), findsOneWidget);

      await tester.tap(find.text('Per individu'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Atur / pecah pembayaran'), findsWidgets);

      await tester.tap(find.text('Catat bayar antar anggota (X → Y)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '10000');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Simpan pembayaran'));
      await tester.tap(find.text('Simpan pembayaran'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Dibayar: Rp10.000'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Dibayar: Rp10.000'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await db.close();
    },
  );
}
