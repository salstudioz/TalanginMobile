import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/remote_data_source.dart';
import '../../../core/network/sync_engine.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../models/settlement_models.dart';

class SettlementRepository {
  SettlementRepository({
    required this.db,
    required this.remote,
    required this.syncEngine,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;
  final SyncEngine syncEngine;
  static const _uuid = Uuid();

  bool get _hasRemote => remote != null && remote!.isRemoteEnabled;

  Stream<List<SettlementModel>> watchGroupSettlements({
    required String groupId,
    required String actorUserId,
  }) {
    final query = db.select(db.settlements)
      ..where((t) => t.groupId.equals(groupId))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);

    return query.watch().asyncMap((rows) async {
      await _requireAcceptedMember(groupId: groupId, userId: actorUserId);
      return rows.map(_map).toList();
    });
  }

  Future<SettlementModel> recordSettlement({
    required String groupId,
    required String actorUserId,
    required String fromMember,
    required String toMember,
    required int targetAmount,
    required int paidAmount,
    String? note,
    bool isOnline = true,
  }) async {
    await _requireAcceptedMember(groupId: groupId, userId: actorUserId);
    if (fromMember == toMember) {
      throw const ValidationException('Pengirim dan penerima tidak boleh sama.');
    }
    if (targetAmount <= 0) {
      throw const ValidationException('Nominal kewajiban harus lebih dari Rp0.');
    }
    if (paidAmount < 0 || paidAmount > targetAmount) {
      throw const ValidationException(
        'Nominal dibayar tidak boleh negatif atau melebihi tagihan.',
      );
    }

    final status = switch (paidAmount) {
      0 => SettlementStatus.unpaid,
      final p when p == targetAmount => SettlementStatus.completed,
      _ => SettlementStatus.partial,
    };

    final now = DateTime.now().toUtc();
    final settlement = SettlementModel(
      id: _uuid.v4(),
      groupId: groupId,
      fromMember: fromMember,
      toMember: toMember,
      amount: targetAmount,
      paidAmount: paidAmount,
      status: status,
      note: note?.trim().isEmpty ?? true ? null : note!.trim(),
      createdBy: actorUserId,
      paidAt: paidAmount > 0 ? now : null,
      version: 1,
      syncStatus: (_hasRemote && !isOnline) || !isOnline
          ? SyncStatus.pending
          : SyncStatus.synced,
      createdAt: now,
      updatedAt: now,
    );

    if (_hasRemote && isOnline) {
      final created = await remote!.upsertSettlement(
        settlement: settlement,
        expectedVersion: 1,
        isNew: true,
      );
      await _saveLocal(created);
      return created;
    }

    await db.transaction(() async {
      await _saveLocal(settlement);
      if (_hasRemote || !isOnline) {
        await syncEngine.enqueue(
          entityType: 'settlement',
          entityId: settlement.id,
          groupId: groupId,
          operation: 'create',
          payload: _serialize(settlement),
        );
      }
    });

    return settlement;
  }

  Future<SettlementModel> addPayment({
    required String settlementId,
    required String actorUserId,
    required int additionalPaidAmount,
    required int expectedVersion,
    String? note,
    bool isOnline = true,
  }) async {
    final existing = await (db.select(db.settlements)
          ..where((t) => t.id.equals(settlementId)))
        .getSingleOrNull();
    if (existing == null) {
      throw const NotFoundException('Catatan pelunasan tidak ditemukan.');
    }
    await _requireSettlementPermission(
      existing: existing,
      actorUserId: actorUserId,
    );
    if (existing.status == 'cancelled') {
      throw const ValidationException(
        'Pelunasan yang sudah dibatalkan tidak dapat ditambahkan pembayaran.',
      );
    }
    if (existing.version != expectedVersion) {
      throw const SyncConflictException(
        'Catatan pelunasan sudah diperbarui anggota lain.',
      );
    }
    if (additionalPaidAmount <= 0) {
      throw const ValidationException('Nominal pembayaran harus lebih dari Rp0.');
    }

    final newPaid = existing.paidAmount + additionalPaidAmount;
    if (newPaid > existing.amount) {
      throw const ValidationException(
        'Total pembayaran melebihi sisa kewajiban.',
      );
    }

    final nextStatus = newPaid == existing.amount
        ? SettlementStatus.completed
        : SettlementStatus.partial;

    final now = DateTime.now().toUtc();
    final updated = _map(existing).copyWith(
      paidAmount: newPaid,
      status: nextStatus,
      note: note?.trim().isEmpty ?? true ? existing.note : note!.trim(),
      paidAt: now,
      version: existing.version + 1,
      syncStatus: (_hasRemote && !isOnline) || !isOnline
          ? SyncStatus.pending
          : SyncStatus.synced,
      updatedAt: now,
    );

    if (_hasRemote && isOnline) {
      final remoteUpdated = await remote!.upsertSettlement(
        settlement: updated,
        expectedVersion: expectedVersion,
        isNew: false,
      );
      await _saveLocal(remoteUpdated);
      return remoteUpdated;
    }

    await db.transaction(() async {
      await _saveLocal(updated);
      if (_hasRemote || !isOnline) {
        await syncEngine.enqueue(
          entityType: 'settlement',
          entityId: updated.id,
          groupId: updated.groupId,
          operation: 'update',
          expectedVersion: expectedVersion,
          payload: _serialize(updated),
        );
      }
    });

    return updated;
  }

  Future<SettlementModel> cancelSettlement({
    required String settlementId,
    required String actorUserId,
    required int expectedVersion,
    bool isOnline = true,
  }) async {
    final existing = await (db.select(db.settlements)
          ..where((t) => t.id.equals(settlementId)))
        .getSingleOrNull();
    if (existing == null) {
      throw const NotFoundException('Catatan pelunasan tidak ditemukan.');
    }
    await _requireSettlementPermission(
      existing: existing,
      actorUserId: actorUserId,
    );
    if (existing.version != expectedVersion) {
      throw const SyncConflictException(
        'Catatan pelunasan sudah diperbarui anggota lain.',
      );
    }

    final now = DateTime.now().toUtc();
    final updated = _map(existing).copyWith(
      status: SettlementStatus.cancelled,
      version: existing.version + 1,
      syncStatus: (_hasRemote && !isOnline) || !isOnline
          ? SyncStatus.pending
          : SyncStatus.synced,
      updatedAt: now,
    );

    if (_hasRemote && isOnline) {
      final remoteUpdated = await remote!.upsertSettlement(
        settlement: updated,
        expectedVersion: expectedVersion,
        isNew: false,
      );
      await _saveLocal(remoteUpdated);
      return remoteUpdated;
    }

    await db.transaction(() async {
      await _saveLocal(updated);
      if (_hasRemote || !isOnline) {
        await syncEngine.enqueue(
          entityType: 'settlement',
          entityId: updated.id,
          groupId: updated.groupId,
          operation: 'update',
          expectedVersion: expectedVersion,
          payload: _serialize(updated),
        );
      }
    });

    return updated;
  }

  Future<void> _saveLocal(SettlementModel st) async {
    await db.into(db.settlements).insertOnConflictUpdate(
          SettlementsCompanion.insert(
            id: st.id,
            groupId: st.groupId,
            fromMember: st.fromMember,
            toMember: st.toMember,
            amount: st.amount,
            paidAmount: Value(st.paidAmount),
            status: Value(st.status.value),
            note: Value(st.note),
            createdBy: st.createdBy,
            paidAt: Value(st.paidAt),
            version: Value(st.version),
            syncStatus: Value(st.syncStatus.value),
            createdAt: st.createdAt,
            updatedAt: st.updatedAt,
          ),
        );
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
        'Hanya anggota aktif grup yang dapat mengakses pelunasan.',
      );
    }
  }

  Future<void> _requireSettlementPermission({
    required Settlement existing,
    required String actorUserId,
  }) async {
    final member = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(existing.groupId) &
                t.userId.equals(actorUserId) &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (member == null) {
      throw const ForbiddenException('Anda bukan anggota aktif grup ini.');
    }
    final isParty = existing.createdBy == actorUserId ||
        existing.fromMember == actorUserId ||
        existing.toMember == actorUserId ||
        member.role == 'admin';
    if (!isParty) {
      throw const ForbiddenException(
        'Hanya pihak terkait atau admin grup yang dapat mengubah pelunasan.',
      );
    }
  }

  Map<String, dynamic> _serialize(SettlementModel s) {
    return {
      'id': s.id,
      'group_id': s.groupId,
      'from_member': s.fromMember,
      'to_member': s.toMember,
      'amount': s.amount,
      'paid_amount': s.paidAmount,
      'status': s.status.value,
      'note': s.note,
      'created_by': s.createdBy,
      'paid_at': s.paidAt?.toIso8601String(),
      'version': s.version,
      'created_at': s.createdAt.toIso8601String(),
      'updated_at': s.updatedAt.toIso8601String(),
    };
  }

  SettlementModel _map(Settlement row) {
    return SettlementModel(
      id: row.id,
      groupId: row.groupId,
      fromMember: row.fromMember,
      toMember: row.toMember,
      amount: row.amount,
      paidAmount: row.paidAmount,
      status: SettlementStatus.fromValue(row.status),
      note: row.note,
      createdBy: row.createdBy,
      paidAt: row.paidAt,
      version: row.version,
      syncStatus: SyncStatus.fromValue(row.syncStatus),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}

final settlementRepositoryProvider = Provider<SettlementRepository>((ref) {
  return SettlementRepository(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
});

