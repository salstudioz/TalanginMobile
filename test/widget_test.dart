import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:talangin/app/app.dart';
import 'package:talangin/core/database/app_database.dart';
import 'package:talangin/core/network/sync_engine.dart';
import 'package:talangin/features/profiles/viewmodels/app_preferences_viewmodel.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'Full user flow: Onboarding -> Demo Auth -> Beranda -> Navigation tabs',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase(NativeDatabase.memory());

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

      // 1. Onboarding Screen
      expect(
        find.text('Urus pengeluaran bareng, tanpa hitung-hitungan ribet.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Mulai'));
      await tester.pumpAndSettle();

      // 2. Auth Screen -> Load Bandung demo workspace
      expect(find.text('Masuk ke akun Talangin Anda.'), findsOneWidget);
      await tester.ensureVisible(find.text('Buka contoh grup (Bandung)'));
      await tester.tap(find.text('Buka contoh grup (Bandung)'));
      await tester.pumpAndSettle();

      // 2b. V2 Interactive Overlay Tutorial appears on first install, supports steps & skip
      expect(find.text('Panduan 1/5'), findsOneWidget);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan 2/5'), findsOneWidget);
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan 1/5'), findsOneWidget);
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan 1/5'), findsNothing);

      // 3. Beranda renders Bandung group summary & exact Blueprint numbers
      expect(find.text('Liburan ke Bandung'), findsWidgets);
      expect(find.text('Rp560.000'), findsOneWidget);
      expect(find.text('+Rp60.000'), findsOneWidget);
      expect(find.text('Tambah pengeluaran'), findsOneWidget);

      // 4. Switch to Transaksi tab -> separated Pengeluaran & Pelunasan tabs
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Transaksi'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Pengeluaran (4)'), findsOneWidget);
      expect(find.textContaining('Pelunasan (0)'), findsOneWidget);

      // 5. Switch to Anggota tab
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Anggota'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Andi Pratama'), findsOneWidget);
      expect(find.text('BDG2026A'), findsOneWidget);

      // 6. Switch to Pengaturan tab
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Pengaturan'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('@andi'), findsOneWidget);

      // 7. Create group from GroupSwitcherSheet and then delete it as Admin
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Beranda'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.chevronDown).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buat grup'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Owabong');
      await tester.tap(find.text('Buat grup').last);
      await tester.pumpAndSettle();
      expect(find.text('Owabong'), findsWidgets);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Anggota'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus grup ini'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus grup'));
      await tester.pumpAndSettle();
      expect(find.text('Liburan ke Bandung'), findsWidgets);

      // 8. Invite @eka via username: button disables to 'Diundang' & shows under 'Undangan terkirim' (not 'Menunggu persetujuan')
      await tester.drag(find.byType(ListView).last, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambah anggota lewat username'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'eka');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Undang'));
      await tester.tap(find.widgetWithText(FilledButton, 'Undang'));
      await tester.pumpAndSettle();
      expect(find.text('Diundang'), findsOneWidget);

      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('Undangan terkirim'), findsOneWidget);
      expect(find.text('Menunggu respon'), findsOneWidget);
      expect(find.text('Menunggu persetujuan'), findsNothing);
      expect(find.text('Setujui'), findsNothing);

      // 9. Change password with confirmation & delete account with double confirmation in Pengaturan
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Pengaturan'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Ubah kata sandi'), 150);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ubah kata sandi'));
      await tester.pumpAndSettle();
      final pwdFields = find.byType(TextField);
      await tester.enterText(pwdFields.at(0), 'talangin123');
      await tester.enterText(pwdFields.at(1), 'baru1234');
      await tester.enterText(pwdFields.at(2), 'baru1234');
      await tester.tap(find.text('Ubah sandi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, ubah sandi'));
      await tester.pumpAndSettle();
      expect(find.text('Kata sandi berhasil diperbarui.'), findsOneWidget);

      // 9b. Replay tutorial from Pengaturan, dismiss with X, verify logout -> login doesn't auto-show
      await tester.scrollUntilVisible(find.text('Putar ulang tutorial aplikasi'), 150);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Putar ulang tutorial aplikasi'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan 1/5'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup tutorial'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan 1/5'), findsNothing);

      // Navigate back to Pengaturan, logout, log back in -> tutorial should NOT appear
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Pengaturan'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Keluar dari akun'), 150);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keluar dari akun'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'andi');
      await tester.enterText(find.byType(TextField).at(1), 'baru1234');
      await tester.tap(find.text('Masuk').last);
      await tester.pumpAndSettle();
      expect(find.text('Panduan 1/5'), findsNothing);

      // Re-open Pengaturan to delete account
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Pengaturan'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Hapus akun'), 150);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus akun'));
      await tester.pumpAndSettle();
      final delFields = find.byType(TextField);
      await tester.enterText(delFields.at(0), 'HAPUS');
      await tester.enterText(delFields.at(1), 'baru1234');
      await tester.tap(find.text('Lanjutkan hapus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus permanen'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk ke akun Talangin Anda.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await db.close();
    },
  );
}
