import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/remote_data_source.dart';
import '../../../core/network/sync_engine.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../domain/expense_splitter.dart';
import '../models/expense_models.dart';

class ExpenseRepository {
  ExpenseRepository({
    required this.db,
    required this.remote,
    required this.syncEngine,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;
  final SyncEngine syncEngine;
  static const _uuid = Uuid();

  bool get _hasRemote => remote != null && remote!.isRemoteEnabled;

  Stream<List<ExpenseWithShares>> watchGroupExpenses({
    required String groupId,
    required String actorUserId,
  }) {
    final query = (db.select(db.expenses)
          ..where(
            (t) => t.groupId.equals(groupId) & t.isDeleted.equals(false),
          )
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.createdAt),
          ]));

    return query.watch().asyncMap((rows) async {
      await _requireAcceptedMember(groupId: groupId, userId: actorUserId);
      if (rows.isEmpty) return const <ExpenseWithShares>[];

      final expenseIds = rows.map((e) => e.id).toList();
      final shareRows = await (db.select(db.expenseShares)
            ..where((t) => t.expenseId.isIn(expenseIds)))
          .get();

      final shareMap = <String, List<ExpenseShareModel>>{};
      for (final s in shareRows) {
        shareMap.putIfAbsent(s.expenseId, () => []).add(_mapShare(s));
      }

      return rows
          .map(
            (e) => ExpenseWithShares(
              expense: _mapExpense(e),
              shares: shareMap[e.id] ?? const [],
            ),
          )
          .toList();
    });
  }

  Future<ExpenseWithShares> getExpense({
    required String expenseId,
    required String actorUserId,
  }) async {
    final row = await (db.select(db.expenses)
          ..where((t) => t.id.equals(expenseId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (row == null) {
      throw const NotFoundException('Pengeluaran tidak ditemukan.');
    }
    await _requireAcceptedMember(groupId: row.groupId, userId: actorUserId);
    final shareRows = await (db.select(db.expenseShares)
          ..where((t) => t.expenseId.equals(expenseId)))
        .get();
    return ExpenseWithShares(
      expense: _mapExpense(row),
      shares: shareRows.map(_mapShare).toList(),
    );
  }

  Future<ExpenseWithShares> createExpense({
    required String groupId,
    required String actorUserId,
    required String title,
    required int amount,
    required String paidBy,
    required SplitMethod splitMethod,
    required Map<String, int> sharesByMember,
    required DateTime date,
    String? note,
    bool isOnline = true,
  }) async {
    await _requireAcceptedMember(groupId: groupId, userId: actorUserId);

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw const ValidationException('Nama pengeluaran wajib diisi.');
    }
    if (amount <= 0) {
      throw const ValidationException('Nominal pengeluaran harus lebih dari Rp0.');
    }

    final normalizedShares = _validateShares(
      amount: amount,
      splitMethod: splitMethod,
      sharesByMember: sharesByMember,
    );

    await _requireValidLedgerMember(groupId: groupId, userId: paidBy);
    for (final memberId in normalizedShares.keys) {
      await _requireValidLedgerMember(groupId: groupId, userId: memberId);
    }

    final now = DateTime.now().toUtc();
    final expenseId = _uuid.v4();
    final expense = ExpenseModel(
      id: expenseId,
      groupId: groupId,
      title: cleanTitle,
      amount: amount,
      paidBy: paidBy,
      createdBy: actorUserId,
      splitMethod: splitMethod,
      date: date.toUtc(),
      note: note?.trim().isEmpty ?? true ? null : note!.trim(),
      version: 1,
      syncStatus: (_hasRemote && !isOnline) || !isOnline
          ? SyncStatus.pending
          : SyncStatus.synced,
      createdAt: now,
      updatedAt: now,
    );

    final shareModels = normalizedShares.entries
        .map(
          (e) => ExpenseShareModel(
            id: _uuid.v4(),
            expenseId: expenseId,
            memberId: e.key,
            shareAmount: e.value,
          ),
        )
        .toList();

    if (_hasRemote && isOnline) {
      final created = await remote!.createExpense(
        expense: expense,
        shares: shareModels,
      );
      await _saveLocalAtomic(
        expense: created.expense,
        shares: created.shares,
        replaceShares: true,
      );
      return created;
    }

    await db.transaction(() async {
      await _saveLocalAtomic(
        expense: expense,
        shares: shareModels,
        replaceShares: true,
      );
      if (_hasRemote || !isOnline) {
        await syncEngine.enqueue(
          entityType: 'expense',
          entityId: expense.id,
          groupId: expense.groupId,
          operation: 'create',
          payload: _serializePayload(expense, shareModels),
        );
      }
    });

    return ExpenseWithShares(expense: expense, shares: shareModels);
  }

  Future<ExpenseWithShares> updateExpense({
    required String expenseId,
    required String actorUserId,
    required int expectedVersion,
    required String title,
    required int amount,
    required String paidBy,
    required SplitMethod splitMethod,
    required Map<String, int> sharesByMember,
    required DateTime date,
    String? note,
    bool isOnline = true,
  }) async {
    final existing = await (db.select(db.expenses)
          ..where((t) => t.id.equals(expenseId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) {
      throw const NotFoundException('Pengeluaran tidak ditemukan.');
    }

    await _requireEditPermission(
      groupId: existing.groupId,
      createdBy: existing.createdBy,
      actorUserId: actorUserId,
    );

    if (existing.version != expectedVersion) {
      throw const SyncConflictException(
        'Konflik sinkronisasi: pengeluaran ini baru diubah anggota lain.',
      );
    }

    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw const ValidationException('Nama pengeluaran wajib diisi.');
    }

    final normalizedShares = _validateShares(
      amount: amount,
      splitMethod: splitMethod,
      sharesByMember: sharesByMember,
    );

    await _requireValidLedgerMember(groupId: existing.groupId, userId: paidBy);
    for (final memberId in normalizedShares.keys) {
      await _requireValidLedgerMember(groupId: existing.groupId, userId: memberId);
    }

    final now = DateTime.now().toUtc();
    final updated = ExpenseModel(
      id: existing.id,
      groupId: existing.groupId,
      title: cleanTitle,
      amount: amount,
      paidBy: paidBy,
      createdBy: existing.createdBy,
      splitMethod: splitMethod,
      date: date.toUtc(),
      note: note?.trim().isEmpty ?? true ? null : note!.trim(),
      version: existing.version + 1,
      syncStatus: (_hasRemote && !isOnline) || !isOnline
          ? SyncStatus.pending
          : SyncStatus.synced,
      createdAt: existing.createdAt,
      updatedAt: now,
    );

    final shareModels = normalizedShares.entries
        .map(
          (e) => ExpenseShareModel(
            id: _uuid.v4(),
            expenseId: existing.id,
            memberId: e.key,
            shareAmount: e.value,
          ),
        )
        .toList();

    if (_hasRemote && isOnline) {
      final remoteUpdated = await remote!.updateExpense(
        expense: updated,
        shares: shareModels,
        expectedVersion: expectedVersion,
      );
      await _saveLocalAtomic(
        expense: remoteUpdated.expense,
        shares: remoteUpdated.shares,
        replaceShares: true,
      );
      return remoteUpdated;
    }

    await db.transaction(() async {
      await _saveLocalAtomic(
        expense: updated,
        shares: shareModels,
        replaceShares: true,
      );
      if (_hasRemote || !isOnline) {
        await syncEngine.enqueue(
          entityType: 'expense',
          entityId: updated.id,
          groupId: updated.groupId,
          operation: 'update',
          expectedVersion: expectedVersion,
          payload: _serializePayload(updated, shareModels),
        );
      }
    });

    return ExpenseWithShares(expense: updated, shares: shareModels);
  }

  Future<void> deleteExpense({
    required String expenseId,
    required String actorUserId,
    required int expectedVersion,
    bool isOnline = true,
  }) async {
    final existing = await (db.select(db.expenses)
          ..where((t) => t.id.equals(expenseId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) {
      throw const NotFoundException('Pengeluaran tidak ditemukan.');
    }

    await _requireEditPermission(
      groupId: existing.groupId,
      createdBy: existing.createdBy,
      actorUserId: actorUserId,
    );

    if (existing.version != expectedVersion) {
      throw const SyncConflictException(
        'Konflik sinkronisasi: pengeluaran ini sudah diubah anggota lain.',
      );
    }

    if (_hasRemote && isOnline) {
      await remote!.deleteExpense(
        expenseId: expenseId,
        expectedVersion: expectedVersion,
      );
    }

    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.expenses)..where((t) => t.id.equals(expenseId)))
          .write(
        ExpensesCompanion(
          isDeleted: const Value(true),
          version: Value(existing.version + 1),
          syncStatus: Value((_hasRemote && !isOnline) || !isOnline ? 'pending' : 'synced'),
          updatedAt: Value(now),
        ),
      );
      if (_hasRemote && !isOnline || (!_hasRemote && !isOnline)) {
        await syncEngine.enqueue(
          entityType: 'expense',
          entityId: expenseId,
          groupId: existing.groupId,
          operation: 'delete',
          expectedVersion: expectedVersion,
          payload: {'id': expenseId, 'group_id': existing.groupId},
        );
      }
    });
  }

  Map<String, int> _validateShares({
    required int amount,
    required SplitMethod splitMethod,
    required Map<String, int> sharesByMember,
  }) {
    switch (splitMethod) {
      case SplitMethod.equal:
        return ExpenseSplitter.splitEqually(
          amount: amount,
          participantIds: sharesByMember.keys.toList(),
        );
      case SplitMethod.custom:
        return ExpenseSplitter.validateCustomShares(
          amount: amount,
          sharesByMember: sharesByMember,
        );
    }
  }

  Future<void> _saveLocalAtomic({
    required ExpenseModel expense,
    required List<ExpenseShareModel> shares,
    required bool replaceShares,
  }) async {
    await db.into(db.expenses).insertOnConflictUpdate(
          ExpensesCompanion.insert(
            id: expense.id,
            groupId: expense.groupId,
            title: expense.title,
            amount: expense.amount,
            paidBy: expense.paidBy,
            createdBy: expense.createdBy,
            splitMethod: Value(expense.splitMethod.value),
            date: expense.date,
            note: Value(expense.note),
            version: Value(expense.version),
            isDeleted: Value(expense.isDeleted),
            syncStatus: Value(expense.syncStatus.value),
            createdAt: expense.createdAt,
            updatedAt: expense.updatedAt,
          ),
        );
    if (replaceShares) {
      await (db.delete(db.expenseShares)
            ..where((t) => t.expenseId.equals(expense.id)))
          .go();
    }
    for (final s in shares) {
      await db.into(db.expenseShares).insertOnConflictUpdate(
            ExpenseSharesCompanion.insert(
              id: s.id,
              expenseId: s.expenseId,
              memberId: s.memberId,
              shareAmount: s.shareAmount,
            ),
          );
    }
  }

  Future<void> _requireAcceptedMember({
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
    if (row == null) {
      throw const ForbiddenException(
        'Hanya anggota grup yang diterima yang dapat melihat atau mencatat pengeluaran.',
      );
    }
  }

  Future<void> _requireValidLedgerMember({
    required String groupId,
    required String userId,
  }) async {
    final row = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(userId) &
                (t.status.equals('accepted') | t.status.equals('archived')),
          ))
        .getSingleOrNull();
    if (row == null) {
      throw const ValidationException(
        'Pembayar atau peserta harus terdaftar sebagai anggota grup.',
      );
    }
  }

  Future<void> _requireEditPermission({
    required String groupId,
    required String createdBy,
    required String actorUserId,
  }) async {
    final member = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(actorUserId) &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (member == null) {
      throw const ForbiddenException('Anda bukan anggota aktif grup ini.');
    }
    if (createdBy != actorUserId && member.role != 'admin') {
      throw const ForbiddenException(
        'Hanya pembuat transaksi atau admin grup yang dapat mengubah pengeluaran ini.',
      );
    }
  }

  Map<String, dynamic> _serializePayload(
    ExpenseModel e,
    List<ExpenseShareModel> shares,
  ) {
    return {
      'id': e.id,
      'group_id': e.groupId,
      'title': e.title,
      'amount': e.amount,
      'paid_by': e.paidBy,
      'created_by': e.createdBy,
      'split_method': e.splitMethod.value,
      'date': e.date.toIso8601String(),
      'note': e.note,
      'version': e.version,
      'created_at': e.createdAt.toIso8601String(),
      'updated_at': e.updatedAt.toIso8601String(),
      'shares': shares
          .map(
            (s) => {
              'id': s.id,
              'member_id': s.memberId,
              'share_amount': s.shareAmount,
            },
          )
          .toList(),
    };
  }

  ExpenseModel _mapExpense(Expense row) {
    return ExpenseModel(
      id: row.id,
      groupId: row.groupId,
      title: row.title,
      amount: row.amount,
      paidBy: row.paidBy,
      createdBy: row.createdBy,
      splitMethod: SplitMethod.fromValue(row.splitMethod),
      date: row.date,
      note: row.note,
      version: row.version,
      isDeleted: row.isDeleted,
      syncStatus: SyncStatus.fromValue(row.syncStatus),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  ExpenseShareModel _mapShare(ExpenseShare row) {
    return ExpenseShareModel(
      id: row.id,
      expenseId: row.expenseId,
      memberId: row.memberId,
      shareAmount: row.shareAmount,
    );
  }
}

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  return ExpenseRepository(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
});

