import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/remote_data_source.dart';
import '../../../core/network/sync_engine.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../profiles/models/profile_model.dart';
import '../models/member_models.dart';

class MemberRepository {
  MemberRepository({
    required this.db,
    required this.remote,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;

  bool get _hasRemote => remote != null && remote!.isRemoteEnabled;

  Future<bool> isAcceptedMember({
    required String groupId,
    required String userId,
  }) async {
    final row = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(userId) &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    return row != null;
  }

  Future<bool> isGroupAdmin({
    required String groupId,
    required String userId,
  }) async {
    final row = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(userId) &
                t.role.equals('admin') &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> requireAcceptedMember({
    required String groupId,
    required String userId,
  }) async {
    if (!await isAcceptedMember(groupId: groupId, userId: userId)) {
      throw const ForbiddenException(
        'Hanya anggota yang diterima yang dapat mengakses data grup ini.',
      );
    }
  }

  Stream<List<GroupMemberModel>> watchGroupMembers({
    required String groupId,
    required String actorUserId,
  }) {
    final query = db.select(db.groupMembers).join([
      innerJoin(
        db.profiles,
        db.profiles.id.equalsExp(db.groupMembers.userId),
      ),
    ])
      ..where(db.groupMembers.groupId.equals(groupId))
      ..orderBy([
        OrderingTerm.asc(db.groupMembers.role),
        OrderingTerm.asc(db.profiles.displayName),
      ]);

    return query.watch().asyncMap((rows) async {
      final isMember = rows.any(
        (r) =>
            r.readTable(db.groupMembers).userId == actorUserId &&
            r.readTable(db.groupMembers).status == 'accepted',
      );
      if (!isMember) {
        throw const ForbiddenException(
          'Anda tidak terdaftar sebagai anggota aktif grup ini.',
        );
      }
      return rows.map((r) {
        final gm = r.readTable(db.groupMembers);
        final p = r.readTable(db.profiles);
        return GroupMemberModel(
          groupId: gm.groupId,
          userId: gm.userId,
          role: MemberRole.fromValue(gm.role),
          status: MembershipStatus.fromValue(gm.status),
          joinedAt: gm.joinedAt,
          updatedAt: gm.updatedAt,
          profile: ProfileModel(
            id: p.id,
            username: p.username,
            displayName: p.displayName,
            avatarUrl: p.avatarUrl,
            createdAt: p.createdAt,
            updatedAt: p.updatedAt,
          ),
        );
      }).toList();
    });
  }

  Future<bool> hasMemberTransactions({
    required String groupId,
    required String memberId,
  }) async {
    final paidRow = await (db.select(db.expenses)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.isDeleted.equals(false) &
                t.paidBy.equals(memberId),
          )
          ..limit(1))
        .getSingleOrNull();
    if (paidRow != null) return true;

    final shareQuery = db.select(db.expenseShares).join([
      innerJoin(
        db.expenses,
        db.expenses.id.equalsExp(db.expenseShares.expenseId),
      ),
    ])
      ..where(
        db.expenses.groupId.equals(groupId) &
            db.expenses.isDeleted.equals(false) &
            db.expenseShares.memberId.equals(memberId),
      )
      ..limit(1);
    final shareRows = await shareQuery.get();
    if (shareRows.isNotEmpty) return true;

    final settlementRow = await (db.select(db.settlements)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.status.equals('cancelled').not() &
                (t.fromMember.equals(memberId) | t.toMember.equals(memberId)),
          )
          ..limit(1))
        .getSingleOrNull();
    return settlementRow != null;
  }

  Future<String> removeOrArchiveMember({
    required String groupId,
    required String actorUserId,
    required String targetUserId,
    bool archive = false,
    String? replacementUserId,
  }) async {
    if (!await isGroupAdmin(groupId: groupId, userId: actorUserId)) {
      throw const ForbiddenException(
        'Hanya admin grup yang dapat mengelola anggota.',
      );
    }
    if (targetUserId == actorUserId) {
      throw const ValidationException(
        'Admin tidak dapat menghapus dirinya sendiri secara langsung.',
      );
    }

    if (_hasRemote) {
      final result = await remote!.removeOrArchiveMember(
        groupId: groupId,
        targetUserId: targetUserId,
        archive: archive,
        replacementUserId: replacementUserId,
      );
      await _applyLocalMemberChange(
        groupId: groupId,
        targetUserId: targetUserId,
        result: result,
        replacementUserId: replacementUserId,
      );
      return result;
    }

    final hasTx = await hasMemberTransactions(
      groupId: groupId,
      memberId: targetUserId,
    );

    if (replacementUserId != null) {
      if (replacementUserId == targetUserId) {
        throw const ValidationException(
          'Anggota pengganti harus berbeda dari anggota yang digantikan.',
        );
      }
      if (!await isAcceptedMember(groupId: groupId, userId: replacementUserId)) {
        throw const ValidationException(
          'Anggota pengganti harus anggota aktif di grup ini.',
        );
      }
      await _applyLocalMemberChange(
        groupId: groupId,
        targetUserId: targetUserId,
        result: 'replaced',
        replacementUserId: replacementUserId,
      );
      return 'replaced';
    }

    if (hasTx && !archive) {
      throw const MemberHasTransactionsException();
    }

    final outcome = hasTx ? 'archived' : 'removed';
    await _applyLocalMemberChange(
      groupId: groupId,
      targetUserId: targetUserId,
      result: outcome,
    );
    return outcome;
  }

  Future<void> _applyLocalMemberChange({
    required String groupId,
    required String targetUserId,
    required String result,
    String? replacementUserId,
  }) async {
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      if (result == 'replaced' && replacementUserId != null) {
        await (db.update(db.expenses)
              ..where(
                (t) =>
                    t.groupId.equals(groupId) &
                    t.paidBy.equals(targetUserId),
              ))
            .write(
          ExpensesCompanion(
            paidBy: Value(replacementUserId),
            updatedAt: Value(now),
          ),
        );

        final groupExpenses = await (db.select(db.expenses)
              ..where((t) => t.groupId.equals(groupId)))
            .get();
        for (final exp in groupExpenses) {
          final targetShare = await (db.select(db.expenseShares)
                ..where(
                  (t) =>
                      t.expenseId.equals(exp.id) &
                      t.memberId.equals(targetUserId),
                ))
              .getSingleOrNull();
          if (targetShare == null) continue;

          final replacementShare = await (db.select(db.expenseShares)
                ..where(
                  (t) =>
                      t.expenseId.equals(exp.id) &
                      t.memberId.equals(replacementUserId),
                ))
              .getSingleOrNull();

          if (replacementShare != null) {
            await (db.update(db.expenseShares)
                  ..where((t) => t.id.equals(replacementShare.id)))
                .write(
              ExpenseSharesCompanion(
                shareAmount: Value(
                  replacementShare.shareAmount + targetShare.shareAmount,
                ),
              ),
            );
            await (db.delete(db.expenseShares)
                  ..where((t) => t.id.equals(targetShare.id)))
                .go();
          } else {
            await (db.update(db.expenseShares)
                  ..where((t) => t.id.equals(targetShare.id)))
                .write(
              ExpenseSharesCompanion(
                memberId: Value(replacementUserId),
              ),
            );
          }
        }

        await (db.update(db.settlements)
              ..where(
                (t) =>
                    t.groupId.equals(groupId) &
                    t.fromMember.equals(targetUserId),
              ))
            .write(
          SettlementsCompanion(
            fromMember: Value(replacementUserId),
            updatedAt: Value(now),
          ),
        );
        await (db.update(db.settlements)
              ..where(
                (t) =>
                    t.groupId.equals(groupId) &
                    t.toMember.equals(targetUserId),
              ))
            .write(
          SettlementsCompanion(
            toMember: Value(replacementUserId),
            updatedAt: Value(now),
          ),
        );

        await (db.update(db.groupMembers)
              ..where(
                (t) =>
                    t.groupId.equals(groupId) &
                    t.userId.equals(targetUserId),
              ))
            .write(
          GroupMembersCompanion(
            status: const Value('removed'),
            updatedAt: Value(now),
          ),
        );
      } else {
        await (db.update(db.groupMembers)
              ..where(
                (t) =>
                    t.groupId.equals(groupId) &
                    t.userId.equals(targetUserId),
              ))
            .write(
          GroupMembersCompanion(
            status: Value(result == 'archived' ? 'archived' : 'removed'),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }
}

final memberRepositoryProvider = Provider<MemberRepository>((ref) {
  return MemberRepository(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
  );
});

