import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../features/expenses/domain/expense_splitter.dart';
import '../database/app_database.dart';

/// Seeds realistic sample workspace matching Blueprint Section 05
/// ("Liburan ke Bandung" with 4 members & 4 expenses totaling Rp560.000)
/// when the user explicitly opts into demo/local sample mode.
abstract final class LocalSeedService {
  static const String andiId = '00000000-0000-4000-8000-000000000001';
  static const String bimaId = '00000000-0000-4000-8000-000000000002';
  static const String citraId = '00000000-0000-4000-8000-000000000003';
  static const String dimasId = '00000000-0000-4000-8000-000000000004';
  static const String ekaId = '00000000-0000-4000-8000-000000000005';

  static const String bandungGroupId = '10000000-0000-4000-8000-000000000001';
  static const String kontrakanGroupId = '10000000-0000-4000-8000-000000000002';

  static String hashPassword(String raw) {
    return sha256.convert(utf8.encode('talangin:$raw')).toString();
  }

  static Future<String> seedBlueprintWorkspace(AppDatabase db) async {
    final now = DateTime.now().toUtc();
    final passHash = hashPassword('talangin123');

    await db.transaction(() async {
      final users = [
        (andiId, 'andi', 'Andi Pratama', 'andi@talangin.id'),
        (bimaId, 'bima', 'Bima Putra', 'bima@talangin.id'),
        (citraId, 'citra', 'Citra Kirana', 'citra@talangin.id'),
        (dimasId, 'dimas', 'Dimas Wijaya', 'dimas@talangin.id'),
        (ekaId, 'eka', 'Eka Santoso', 'eka@talangin.id'),
      ];

      for (final u in users) {
        await db.into(db.profiles).insertOnConflictUpdate(
              ProfilesCompanion.insert(
                id: u.$1,
                username: u.$2,
                displayName: u.$3,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db.into(db.localAccounts).insertOnConflictUpdate(
              LocalAccountsCompanion.insert(
                userId: u.$1,
                email: u.$4,
                passwordHash: passHash,
                isActive: Value(u.$1 == andiId),
                createdAt: now,
              ),
            );
      }

      // Group 1: Liburan ke Bandung (exact Blueprint Section 05 example)
      await db.into(db.groups).insertOnConflictUpdate(
            GroupsCompanion.insert(
              id: bandungGroupId,
              name: 'Liburan ke Bandung',
              currency: const Value('IDR'),
              inviteCode: 'BDG2026A',
              inviteCodeExpiresAt: Value(now.add(const Duration(days: 14))),
              createdBy: andiId,
              version: const Value(1),
              createdAt: now.subtract(const Duration(days: 3)),
              updatedAt: now,
            ),
          );

      for (final memberId in [andiId, bimaId, citraId, dimasId]) {
        await db.into(db.groupMembers).insertOnConflictUpdate(
              GroupMembersCompanion.insert(
                groupId: bandungGroupId,
                userId: memberId,
                role: Value(memberId == andiId ? 'admin' : 'member'),
                status: const Value('accepted'),
                joinedAt: Value(now.subtract(const Duration(days: 3))),
                updatedAt: now,
              ),
            );
      }

      // 4 expenses from Blueprint page 8 -> A +60k, B +20k, C -20k, D -60k
      final existingBandung = await (db.select(db.expenses)
            ..where((t) => t.groupId.equals(bandungGroupId)))
          .get();

      if (existingBandung.isEmpty) {
        final specs = [
          (
            '20000000-0000-4000-8000-000000000001',
            'Tiket masuk',
            200000,
            andiId,
            now.subtract(const Duration(days: 2, hours: 6)),
            'Tiket terusan 4 orang',
          ),
          (
            '20000000-0000-4000-8000-000000000002',
            'Makan siang bersama',
            160000,
            bimaId,
            now.subtract(const Duration(days: 2, hours: 2)),
            'Rumah Makan Sunda',
          ),
          (
            '20000000-0000-4000-8000-000000000003',
            'Wahana',
            120000,
            citraId,
            now.subtract(const Duration(days: 1, hours: 5)),
            null,
          ),
          (
            '20000000-0000-4000-8000-000000000004',
            'Tour guide',
            80000,
            dimasId,
            now.subtract(const Duration(hours: 18)),
            'Patungan jasa pemandu lokal',
          ),
        ];

        final participants = [andiId, bimaId, citraId, dimasId];
        for (final s in specs) {
          await db.into(db.expenses).insert(
                ExpensesCompanion.insert(
                  id: s.$1,
                  groupId: bandungGroupId,
                  title: s.$2,
                  amount: s.$3,
                  paidBy: s.$4,
                  createdBy: s.$4,
                  splitMethod: const Value('equal'),
                  date: s.$5,
                  note: Value(s.$6),
                  createdAt: s.$5,
                  updatedAt: s.$5,
                ),
              );
          final splits = ExpenseSplitter.splitEqually(
            amount: s.$3,
            participantIds: participants,
          );
          var idx = 1;
          for (final entry in splits.entries) {
            await db.into(db.expenseShares).insert(
                  ExpenseSharesCompanion.insert(
                    id: '${s.$1}-s$idx',
                    expenseId: s.$1,
                    memberId: entry.key,
                    shareAmount: entry.value,
                  ),
                );
            idx++;
          }
        }
      }

      // Group 2: Kontrakan Dago — @andi has a pending invitation from @eka
      await db.into(db.groups).insertOnConflictUpdate(
            GroupsCompanion.insert(
              id: kontrakanGroupId,
              name: 'Kontrakan Dago',
              currency: const Value('IDR'),
              inviteCode: 'DAGO9021',
              inviteCodeExpiresAt: Value(now.add(const Duration(days: 10))),
              createdBy: ekaId,
              createdAt: now.subtract(const Duration(days: 1)),
              updatedAt: now,
            ),
          );

      await db.into(db.groupMembers).insertOnConflictUpdate(
            GroupMembersCompanion.insert(
              groupId: kontrakanGroupId,
              userId: ekaId,
              role: const Value('admin'),
              status: const Value('accepted'),
              joinedAt: Value(now.subtract(const Duration(days: 1))),
              updatedAt: now,
            ),
          );
      await db.into(db.groupMembers).insertOnConflictUpdate(
            GroupMembersCompanion.insert(
              groupId: kontrakanGroupId,
              userId: andiId,
              role: const Value('member'),
              status: const Value('pending'),
              updatedAt: now,
            ),
          );

      await db.into(db.groupInvitations).insertOnConflictUpdate(
            GroupInvitationsCompanion.insert(
              id: '30000000-0000-4000-8000-000000000001',
              groupId: kontrakanGroupId,
              invitedUserId: const Value(andiId),
              invitedBy: ekaId,
              method: const Value('username'),
              status: const Value('pending'),
              expiresAt: Value(now.add(const Duration(days: 7))),
              createdAt: now.subtract(const Duration(hours: 6)),
              updatedAt: now,
            ),
          );
    });

    return andiId;
  }
}

