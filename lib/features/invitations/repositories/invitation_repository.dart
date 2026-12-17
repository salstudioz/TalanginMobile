import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/remote_data_source.dart';
import '../../../core/network/sync_engine.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../../shared/extensions/talangin_extensions.dart';
import '../models/invitation_models.dart';

class InvitationRepository {
  InvitationRepository({
    required this.db,
    required this.remote,
    this.syncEngine,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;
  final SyncEngine? syncEngine;
  static const _uuid = Uuid();

  bool get _hasRemote => remote != null && remote!.isRemoteEnabled;

  Stream<List<GroupInvitationModel>> watchIncomingInvitations(String userId) {
    final inviterAlias = db.alias(db.profiles, 'inviter');
    final query = db.select(db.groupInvitations).join([
      innerJoin(
        db.groups,
        db.groups.id.equalsExp(db.groupInvitations.groupId),
      ),
      leftOuterJoin(
        inviterAlias,
        inviterAlias.id.equalsExp(db.groupInvitations.invitedBy),
      ),
    ])
      ..where(
        db.groupInvitations.invitedUserId.equals(userId) &
            db.groupInvitations.method.equals('username') &
            db.groupInvitations.status.equals('pending'),
      )
      ..orderBy([OrderingTerm.desc(db.groupInvitations.createdAt)]);

    return query.watch().map((rows) {
      return rows.map((r) {
        final inv = r.readTable(db.groupInvitations);
        final g = r.readTable(db.groups);
        final inviter = r.readTableOrNull(inviterAlias);
        return GroupInvitationModel(
          id: inv.id,
          groupId: inv.groupId,
          groupName: g.name,
          invitedUserId: inv.invitedUserId,
          invitedBy: inv.invitedBy,
          invitedByUsername: inviter?.username,
          invitedByDisplayName: inviter?.displayName,
          method: InvitationMethod.fromValue(inv.method),
          status: InvitationStatus.fromValue(inv.status),
          expiresAt: inv.expiresAt,
          createdAt: inv.createdAt,
          updatedAt: inv.updatedAt,
        );
      }).toList();
    });
  }

  Stream<List<GroupInvitationModel>> watchGroupInvitations(String groupId) {
    final invitedAlias = db.alias(db.profiles, 'invited');
    final inviterAlias = db.alias(db.profiles, 'inviter');
    final query = db.select(db.groupInvitations).join([
      leftOuterJoin(
        invitedAlias,
        invitedAlias.id.equalsExp(db.groupInvitations.invitedUserId),
      ),
      leftOuterJoin(
        inviterAlias,
        inviterAlias.id.equalsExp(db.groupInvitations.invitedBy),
      ),
    ])
      ..where(db.groupInvitations.groupId.equals(groupId))
      ..orderBy([OrderingTerm.desc(db.groupInvitations.createdAt)]);

    return query.watch().map((rows) {
      return rows.map((r) {
        final inv = r.readTable(db.groupInvitations);
        final invited = r.readTableOrNull(invitedAlias);
        final inviter = r.readTableOrNull(inviterAlias);
        return GroupInvitationModel(
          id: inv.id,
          groupId: inv.groupId,
          invitedUserId: inv.invitedUserId,
          invitedUsername: invited?.username,
          invitedDisplayName: invited?.displayName,
          invitedBy: inv.invitedBy,
          invitedByUsername: inviter?.username,
          invitedByDisplayName: inviter?.displayName,
          method: InvitationMethod.fromValue(inv.method),
          status: InvitationStatus.fromValue(inv.status),
          expiresAt: inv.expiresAt,
          createdAt: inv.createdAt,
          updatedAt: inv.updatedAt,
        );
      }).toList();
    });
  }

  Future<GroupInvitationModel> inviteByUsername({
    required String groupId,
    required String actorUserId,
    required String username,
    Duration? expiresIn,
  }) async {
    final cleanUsername = username.normalizedUsername;
    if (cleanUsername.isEmpty) {
      throw const ValidationException('Masukkan username yang valid.');
    }

    final adminRow = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(actorUserId) &
                t.role.equals('admin') &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (adminRow == null) {
      throw const ForbiddenException('Hanya admin grup yang dapat mengundang anggota.');
    }

    if (_hasRemote) {
      final inv = await remote!.inviteMemberByUsername(
        groupId: groupId,
        username: cleanUsername,
      );
      await syncEngine?.pullGroupBundle(groupId);
      return inv;
    }

    final target = await (db.select(db.profiles)
          ..where((t) => t.username.lower().equals(cleanUsername)))
        .getSingleOrNull();
    if (target == null) {
      throw NotFoundException('Pengguna @$cleanUsername tidak ditemukan.');
    }
    if (target.id == actorUserId) {
      throw const ValidationException('Anda sudah menjadi anggota grup ini.');
    }

    final existingMember = await (db.select(db.groupMembers)
          ..where(
            (t) => t.groupId.equals(groupId) & t.userId.equals(target.id),
          ))
        .getSingleOrNull();
    if (existingMember != null && existingMember.status == 'accepted') {
      throw ValidationException('@$cleanUsername sudah bergabung di grup ini.');
    }

    final now = DateTime.now().toUtc();
    final expiresAt = now.add(expiresIn ?? const Duration(days: 7));
    final invId = _uuid.v4();

    await db.transaction(() async {
      await db.into(db.groupMembers).insertOnConflictUpdate(
            GroupMembersCompanion.insert(
              groupId: groupId,
              userId: target.id,
              role: const Value('member'),
              status: const Value('pending'),
              updatedAt: now,
            ),
          );
      await db.into(db.groupInvitations).insert(
            GroupInvitationsCompanion.insert(
              id: invId,
              groupId: groupId,
              invitedUserId: Value(target.id),
              invitedBy: actorUserId,
              method: const Value('username'),
              status: const Value('pending'),
              expiresAt: Value(expiresAt),
              createdAt: now,
              updatedAt: now,
            ),
          );
    });

    return GroupInvitationModel(
      id: invId,
      groupId: groupId,
      invitedUserId: target.id,
      invitedUsername: target.username,
      invitedDisplayName: target.displayName,
      invitedBy: actorUserId,
      method: InvitationMethod.username,
      status: InvitationStatus.pending,
      expiresAt: expiresAt,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<GroupInvitationModel> requestJoinByCode({
    required String userId,
    required String inviteCode,
  }) async {
    final cleanCode = inviteCode.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      throw const ValidationException('Kode undangan wajib diisi.');
    }

    if (_hasRemote) {
      final inv = await remote!.requestJoinByCode(cleanCode);
      await syncEngine?.pullWorkspaceSnapshot(userId);
      return inv;
    }

    final group = await (db.select(db.groups)
          ..where((t) => t.inviteCode.upper().equals(cleanCode)))
        .getSingleOrNull();
    if (group == null) {
      throw const NotFoundException('Kode undangan tidak ditemukan.');
    }
    if (group.inviteCodeExpiresAt != null &&
        group.inviteCodeExpiresAt!.isBefore(DateTime.now().toUtc())) {
      throw const InvitationExpiredException('Kode undangan sudah kedaluwarsa.');
    }

    final existingMember = await (db.select(db.groupMembers)
          ..where((t) => t.groupId.equals(group.id) & t.userId.equals(userId)))
        .getSingleOrNull();
    if (existingMember != null && existingMember.status == 'accepted') {
      throw const ValidationException('Anda sudah menjadi anggota grup ini.');
    }

    final now = DateTime.now().toUtc();
    final invId = _uuid.v4();
    await db.transaction(() async {
      await db.into(db.groupMembers).insertOnConflictUpdate(
            GroupMembersCompanion.insert(
              groupId: group.id,
              userId: userId,
              role: const Value('member'),
              status: const Value('pending'),
              updatedAt: now,
            ),
          );
      await db.into(db.groupInvitations).insert(
            GroupInvitationsCompanion.insert(
              id: invId,
              groupId: group.id,
              invitedUserId: Value(userId),
              invitedBy: userId,
              method: const Value('code'),
              status: const Value('pending'),
              expiresAt: Value(group.inviteCodeExpiresAt),
              createdAt: now,
              updatedAt: now,
            ),
          );
    });

    return GroupInvitationModel(
      id: invId,
      groupId: group.id,
      groupName: group.name,
      invitedUserId: userId,
      invitedBy: userId,
      method: InvitationMethod.code,
      status: InvitationStatus.pending,
      expiresAt: group.inviteCodeExpiresAt,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> respondToInvitation({
    required String invitationId,
    required String actorUserId,
    required bool accept,
  }) async {
    if (_hasRemote) {
      await remote!.respondToInvitation(
        invitationId: invitationId,
        accept: accept,
      );
      await syncEngine?.pullWorkspaceSnapshot(actorUserId);
      return;
    }

    final inv = await (db.select(db.groupInvitations)
          ..where((t) => t.id.equals(invitationId)))
        .getSingleOrNull();
    if (inv == null) {
      throw const NotFoundException('Undangan tidak ditemukan.');
    }
    if (inv.invitedUserId != actorUserId) {
      throw const ForbiddenException('Undangan ini bukan untuk akun Anda.');
    }
    if (inv.status != 'pending') {
      throw const ValidationException('Undangan ini sudah diproses.');
    }
    final now = DateTime.now().toUtc();
    if (inv.expiresAt != null && inv.expiresAt!.isBefore(now)) {
      await (db.update(db.groupInvitations)
            ..where((t) => t.id.equals(invitationId)))
          .write(
        GroupInvitationsCompanion(
          status: const Value('expired'),
          updatedAt: Value(now),
        ),
      );
      throw const InvitationExpiredException();
    }

    final nextStatus = accept ? 'accepted' : 'declined';
    await db.transaction(() async {
      await (db.update(db.groupInvitations)
            ..where((t) => t.id.equals(invitationId)))
          .write(
        GroupInvitationsCompanion(
          status: Value(nextStatus),
          updatedAt: Value(now),
        ),
      );
      await db.into(db.groupMembers).insertOnConflictUpdate(
            GroupMembersCompanion.insert(
              groupId: inv.groupId,
              userId: actorUserId,
              role: const Value('member'),
              status: Value(nextStatus),
              joinedAt: Value(accept ? now : null),
              updatedAt: now,
            ),
          );
    });
  }

  Future<void> reviewMemberRequest({
    required String groupId,
    required String actorUserId,
    required String targetUserId,
    required bool approve,
  }) async {
    final adminRow = await (db.select(db.groupMembers)
          ..where(
            (t) =>
                t.groupId.equals(groupId) &
                t.userId.equals(actorUserId) &
                t.role.equals('admin') &
                t.status.equals('accepted'),
          ))
        .getSingleOrNull();
    if (adminRow == null) {
      throw const ForbiddenException(
        'Hanya admin grup yang dapat menyetujui permintaan bergabung.',
      );
    }

    if (_hasRemote) {
      await remote!.reviewMemberRequest(
        groupId: groupId,
        userId: targetUserId,
        approve: approve,
      );
      await syncEngine?.pullGroupBundle(groupId);
      return;
    }

    final now = DateTime.now().toUtc();
    final nextStatus = approve ? 'accepted' : 'declined';
    await db.transaction(() async {
      await (db.update(db.groupMembers)
            ..where(
              (t) => t.groupId.equals(groupId) & t.userId.equals(targetUserId),
            ))
          .write(
        GroupMembersCompanion(
          status: Value(nextStatus),
          joinedAt: Value(approve ? now : null),
          updatedAt: Value(now),
        ),
      );
      await (db.update(db.groupInvitations)
            ..where(
              (t) =>
                  t.groupId.equals(groupId) &
                  t.invitedUserId.equals(targetUserId) &
                  t.status.equals('pending'),
            ))
          .write(
        GroupInvitationsCompanion(
          status: Value(nextStatus),
          updatedAt: Value(now),
        ),
      );
    });
  }
}

final invitationRepositoryProvider = Provider<InvitationRepository>((ref) {
  return InvitationRepository(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
});

