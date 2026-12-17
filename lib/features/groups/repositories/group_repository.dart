import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/remote_data_source.dart';
import '../../../core/network/sync_engine.dart';
import '../models/group_models.dart';

class GroupRepository {
  GroupRepository({
    required this.db,
    required this.remote,
    required this.syncEngine,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;
  final SyncEngine syncEngine;
  static const _uuid = Uuid();
  static const _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  bool get _hasRemote => remote != null && remote!.isRemoteEnabled;

  String generateInviteCode() {
    final rng = Random.secure();
    return List.generate(8, (_) => _codeChars[rng.nextInt(_codeChars.length)])
        .join();
  }

  Stream<List<GroupModel>> watchAcceptedGroupsForUser(String userId) {
    final query = db.select(db.groups).join([
      innerJoin(
        db.groupMembers,
        db.groupMembers.groupId.equalsExp(db.groups.id),
      ),
    ])
      ..where(
        db.groupMembers.userId.equals(userId) &
            db.groupMembers.status.equals('accepted'),
      )
      ..orderBy([OrderingTerm.desc(db.groups.updatedAt)]);

    return query.watch().map(
          (rows) => rows.map((r) => _map(r.readTable(db.groups))).toList(),
        );
  }

  Future<GroupModel> getGroupAuthorized({
    required String groupId,
    required String actorUserId,
  }) async {
    final membership = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(actorUserId) &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (membership == null) {
      throw const ForbiddenException(
        'Hanya anggota grup yang diterima yang dapat membuka data grup ini.',
      );
    }

    final row = await (db.select(db.groups)
          ..where((t) => t.id.equals(groupId)))
        .getSingleOrNull();
    if (row == null) {
      throw const NotFoundException('Grup tidak ditemukan.');
    }
    return _map(row);
  }

  Stream<GroupModel?> watchGroupAuthorized({
    required String groupId,
    required String actorUserId,
  }) {
    final query = db.select(db.groups).join([
      innerJoin(
        db.groupMembers,
        db.groupMembers.groupId.equalsExp(db.groups.id),
      ),
    ])
      ..where(
        db.groups.id.equals(groupId) &
            db.groupMembers.userId.equals(actorUserId) &
            db.groupMembers.status.equals('accepted'),
      );

    return query.watchSingleOrNull().map(
          (row) => row == null ? null : _map(row.readTable(db.groups)),
        );
  }

  Future<GroupModel> createGroup({
    required String name,
    required String creatorUserId,
    String currency = 'IDR',
    bool isOnline = true,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationException('Nama grup wajib diisi.');
    }
    final cleanCurrency = currency.trim().toUpperCase();
    final id = _uuid.v4();
    final inviteCode = generateInviteCode();
    final now = DateTime.now().toUtc();
    final expires = now.add(const Duration(days: 14));

    if (_hasRemote && isOnline) {
      final created = await remote!.createGroup(
        id: id,
        name: cleanName,
        currency: cleanCurrency,
        inviteCode: inviteCode,
      );
      await _persistLocalGroupWithAdmin(
        group: created,
        creatorUserId: creatorUserId,
        syncStatus: 'synced',
      );
      return created;
    }

    final group = GroupModel(
      id: id,
      name: cleanName,
      currency: cleanCurrency,
      inviteCode: inviteCode,
      inviteCodeExpiresAt: expires,
      createdBy: creatorUserId,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await db.transaction(() async {
      await _persistLocalGroupWithAdmin(
        group: group,
        creatorUserId: creatorUserId,
        syncStatus: (_hasRemote || !isOnline) ? 'pending' : 'synced',
      );
      if (_hasRemote || !isOnline) {
        await syncEngine.enqueue(
          entityType: 'group',
          entityId: group.id,
          groupId: group.id,
          operation: 'create',
          payload: {
            'id': group.id,
            'name': group.name,
            'currency': group.currency,
            'invite_code': group.inviteCode,
          },
        );
      }
    });

    return group;
  }

  Future<GroupModel> updateGroup({
    required String groupId,
    required String actorUserId,
    required String name,
    required String currency,
    required int expectedVersion,
    bool isOnline = true,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const ValidationException('Nama grup wajib diisi.');
    }

    final membership = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(actorUserId) &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (membership == null || membership.role != 'admin') {
      throw const ForbiddenException(
        'Hanya admin grup yang dapat mengubah pengaturan grup.',
      );
    }

    if (_hasRemote && isOnline) {
      final updated = await remote!.updateGroup(
        groupId: groupId,
        name: cleanName,
        currency: currency,
        expectedVersion: expectedVersion,
      );
      await db.into(db.groups).insertOnConflictUpdate(
            GroupsCompanion.insert(
              id: updated.id,
              name: updated.name,
              currency: Value(updated.currency),
              inviteCode: updated.inviteCode,
              inviteCodeExpiresAt: Value(updated.inviteCodeExpiresAt),
              createdBy: updated.createdBy,
              version: Value(updated.version),
              syncStatus: const Value('synced'),
              createdAt: updated.createdAt,
              updatedAt: updated.updatedAt,
            ),
          );
      return updated;
    }

    final existing = await (db.select(db.groups)
          ..where((t) => t.id.equals(groupId)))
        .getSingleOrNull();
    if (existing == null) {
      throw const NotFoundException('Grup tidak ditemukan.');
    }
    if (existing.version != expectedVersion) {
      throw const SyncConflictException(
        'Informasi grup sudah diubah oleh anggota lain.',
      );
    }

    final now = DateTime.now().toUtc();
    final newVersion = existing.version + 1;
    await db.transaction(() async {
      await (db.update(db.groups)..where((t) => t.id.equals(groupId))).write(
        GroupsCompanion(
          name: Value(cleanName),
          currency: Value(currency.toUpperCase()),
          version: Value(newVersion),
          syncStatus: Value((_hasRemote || !isOnline) ? 'pending' : 'synced'),
          updatedAt: Value(now),
        ),
      );
      if (_hasRemote || !isOnline) {
        await syncEngine.enqueue(
          entityType: 'group',
          entityId: groupId,
          groupId: groupId,
          operation: 'update',
          expectedVersion: expectedVersion,
          payload: {
            'id': groupId,
            'name': cleanName,
            'currency': currency.toUpperCase(),
          },
        );
      }
    });

    final row = await (db.select(db.groups)
          ..where((t) => t.id.equals(groupId)))
        .getSingle();
    return _map(row);
  }

  Future<GroupModel> regenerateInviteCode({
    required String groupId,
    required String actorUserId,
  }) async {
    final membership = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(actorUserId) &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (membership == null || membership.role != 'admin') {
      throw const ForbiddenException(
        'Hanya admin grup yang dapat memperbarui kode undangan.',
      );
    }

    final now = DateTime.now().toUtc();
    final newCode = generateInviteCode();
    final expires = now.add(const Duration(days: 14));

    if (_hasRemote) {
      final updated = await remote!.regenerateInviteCode(
        groupId: groupId,
        inviteCode: newCode,
        expiresAt: expires,
      );
      await db.into(db.groups).insertOnConflictUpdate(
            GroupsCompanion.insert(
              id: updated.id,
              name: updated.name,
              currency: Value(updated.currency),
              inviteCode: updated.inviteCode,
              inviteCodeExpiresAt: Value(updated.inviteCodeExpiresAt),
              createdBy: updated.createdBy,
              version: Value(updated.version),
              syncStatus: const Value('synced'),
              createdAt: updated.createdAt,
              updatedAt: updated.updatedAt,
            ),
          );
      return updated;
    }

    await (db.update(db.groups)..where((t) => t.id.equals(groupId))).write(
      GroupsCompanion(
        inviteCode: Value(newCode),
        inviteCodeExpiresAt: Value(expires),
        updatedAt: Value(now),
      ),
    );
    final row = await (db.select(db.groups)
          ..where((t) => t.id.equals(groupId)))
        .getSingle();
    return _map(row);
  }

  Future<void> deleteGroup({
    required String groupId,
    required String actorUserId,
    bool isOnline = true,
  }) async {
    final membership = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(actorUserId) &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (membership == null || membership.role != 'admin') {
      throw const ForbiddenException(
        'Hanya admin grup yang dapat menghapus grup ini.',
      );
    }

    if (_hasRemote) {
      if (!isOnline) {
        throw const NetworkOfflineException(
          'Menghapus grup memerlukan koneksi internet agar tersinkron ke semua anggota.',
        );
      }
      await remote!.deleteGroup(groupId: groupId);
    }

    await db.transaction(() async {
      await (db.delete(db.syncOutbox)
            ..where((t) => t.groupId.equals(groupId)))
          .go();
      await (db.delete(db.groups)..where((t) => t.id.equals(groupId))).go();
    });
  }

  Future<void> _persistLocalGroupWithAdmin({
    required GroupModel group,
    required String creatorUserId,
    required String syncStatus,
  }) async {
    await db.into(db.groups).insertOnConflictUpdate(
          GroupsCompanion.insert(
            id: group.id,
            name: group.name,
            currency: Value(group.currency),
            inviteCode: group.inviteCode,
            inviteCodeExpiresAt: Value(group.inviteCodeExpiresAt),
            createdBy: group.createdBy,
            version: Value(group.version),
            syncStatus: Value(syncStatus),
            createdAt: group.createdAt,
            updatedAt: group.updatedAt,
          ),
        );
    await db.into(db.groupMembers).insertOnConflictUpdate(
          GroupMembersCompanion.insert(
            groupId: group.id,
            userId: creatorUserId,
            role: const Value('admin'),
            status: const Value('accepted'),
            joinedAt: Value(group.createdAt),
            updatedAt: group.updatedAt,
          ),
        );
  }

  GroupModel _map(Group row) {
    return GroupModel(
      id: row.id,
      name: row.name,
      currency: row.currency,
      inviteCode: row.inviteCode,
      inviteCodeExpiresAt: row.inviteCodeExpiresAt,
      createdBy: row.createdBy,
      version: row.version,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}

final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  return GroupRepository(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
});

