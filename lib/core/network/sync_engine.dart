import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../features/expenses/models/expense_models.dart';
import '../../features/invitations/models/invitation_models.dart';
import '../../features/profiles/models/profile_model.dart';
import '../../features/settlements/models/settlement_models.dart';
import '../../shared/enums/talangin_enums.dart';
import '../database/app_database.dart';
import '../errors/app_exception.dart';
import 'connectivity_service.dart';
import 'remote_data_source.dart';
import 'supabase_config.dart';
import 'supabase_remote_data_source.dart';

class SyncRunResult {
  const SyncRunResult({
    required this.pushedCount,
    required this.conflictCount,
    required this.failedCount,
  });

  final int pushedCount;
  final int conflictCount;
  final int failedCount;

  bool get hasIssues => conflictCount > 0 || failedCount > 0;
}

class SyncEngine {
  SyncEngine({
    required this.db,
    required this.remote,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;
  static const _uuid = Uuid();

  Future<void> enqueue({
    required String entityType,
    required String entityId,
    String? groupId,
    required String operation,
    required Map<String, dynamic> payload,
    int? expectedVersion,
  }) async {
    await db.into(db.syncOutbox).insert(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            entityType: entityType,
            entityId: entityId,
            groupId: Value(groupId),
            operation: operation,
            payloadJson: jsonEncode(payload),
            expectedVersion: Value(expectedVersion),
            status: const Value('pending'),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<int> pendingCount() async {
    final rows = await (db.select(db.syncOutbox)
          ..where((t) => t.status.equals('pending') | t.status.equals('conflict')))
        .get();
    return rows.length;
  }

  Stream<int> watchPendingCount() {
    return (db.select(db.syncOutbox)
          ..where((t) => t.status.equals('pending') | t.status.equals('conflict')))
        .watch()
        .map((rows) => rows.length);
  }

  Future<List<SyncOutboxData>> listConflicts() {
    return (db.select(db.syncOutbox)
          ..where((t) => t.status.equals('conflict'))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Future<SyncRunResult> flushOutbox({
    required bool isOnline,
    String? activeUserId,
  }) async {
    if (!isOnline) {
      return const SyncRunResult(pushedCount: 0, conflictCount: 0, failedCount: 0);
    }

    final pendingRows = await (db.select(db.syncOutbox)
          ..where((t) => t.status.equals('pending'))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();

    var pushed = 0;
    var conflicts = 0;
    var failed = 0;

    for (final item in pendingRows) {
      try {
        final payload = jsonDecode(item.payloadJson) as Map<String, dynamic>;
        if (remote != null && remote!.isRemoteEnabled) {
          await _pushToRemote(item, payload);
        }
        // Mark local entity synced & remove outbox entry
        await _markEntitySynced(item.entityType, item.entityId);
        await (db.delete(db.syncOutbox)..where((t) => t.id.equals(item.id))).go();
        pushed++;
      } on SyncConflictException catch (e) {
        conflicts++;
        await (db.update(db.syncOutbox)..where((t) => t.id.equals(item.id)))
            .write(
          SyncOutboxCompanion(
            status: const Value('conflict'),
            lastError: Value(e.message),
            retryCount: Value(item.retryCount + 1),
          ),
        );
        await _markEntityConflict(item.entityType, item.entityId);
      } catch (e) {
        failed++;
        await (db.update(db.syncOutbox)..where((t) => t.id.equals(item.id)))
            .write(
          SyncOutboxCompanion(
            lastError: Value(e.toString()),
            retryCount: Value(item.retryCount + 1),
          ),
        );
      }
    }

    if (remote != null && remote!.isRemoteEnabled && activeUserId != null) {
      await pullWorkspaceSnapshot(activeUserId);
    }

    return SyncRunResult(
      pushedCount: pushed,
      conflictCount: conflicts,
      failedCount: failed,
    );
  }

  Future<void> _pushToRemote(
    SyncOutboxData item,
    Map<String, dynamic> payload,
  ) async {
    final r = remote!;
    switch (item.entityType) {
      case 'group':
        if (item.operation == 'create') {
          await r.createGroup(
            id: payload['id'] as String,
            name: payload['name'] as String,
            currency: payload['currency'] as String,
            inviteCode: payload['invite_code'] as String,
          );
        } else if (item.operation == 'update') {
          await r.updateGroup(
            groupId: payload['id'] as String,
            name: payload['name'] as String,
            currency: payload['currency'] as String,
            expectedVersion: item.expectedVersion ?? 1,
          );
        }
      case 'expense':
        if (item.operation == 'delete') {
          await r.deleteExpense(
            expenseId: item.entityId,
            expectedVersion: item.expectedVersion ?? 1,
          );
        } else {
          final exp = ExpenseModel(
            id: payload['id'] as String,
            groupId: payload['group_id'] as String,
            title: payload['title'] as String,
            amount: (payload['amount'] as num).toInt(),
            paidBy: payload['paid_by'] as String,
            createdBy: payload['created_by'] as String,
            splitMethod: SplitMethod.fromValue(payload['split_method'] as String),
            date: DateTime.parse(payload['date'] as String),
            note: payload['note'] as String?,
            version: (payload['version'] as num).toInt(),
            createdAt: DateTime.parse(payload['created_at'] as String),
            updatedAt: DateTime.parse(payload['updated_at'] as String),
          );
          final shares = (payload['shares'] as List<dynamic>)
              .cast<Map<String, dynamic>>()
              .map(
                (s) => ExpenseShareModel(
                  id: s['id'] as String,
                  expenseId: exp.id,
                  memberId: s['member_id'] as String,
                  shareAmount: (s['share_amount'] as num).toInt(),
                ),
              )
              .toList();
          if (item.operation == 'create') {
            await r.createExpense(expense: exp, shares: shares);
          } else {
            await r.updateExpense(
              expense: exp,
              shares: shares,
              expectedVersion: item.expectedVersion ?? 1,
            );
          }
        }
      case 'settlement':
        final st = SettlementModel(
          id: payload['id'] as String,
          groupId: payload['group_id'] as String,
          fromMember: payload['from_member'] as String,
          toMember: payload['to_member'] as String,
          amount: (payload['amount'] as num).toInt(),
          paidAmount: (payload['paid_amount'] as num).toInt(),
          status: SettlementStatus.fromValue(payload['status'] as String),
          note: payload['note'] as String?,
          createdBy: payload['created_by'] as String,
          paidAt: payload['paid_at'] != null
              ? DateTime.parse(payload['paid_at'] as String)
              : null,
          version: (payload['version'] as num).toInt(),
          createdAt: DateTime.parse(payload['created_at'] as String),
          updatedAt: DateTime.parse(payload['updated_at'] as String),
        );
        await r.upsertSettlement(
          settlement: st,
          expectedVersion: item.expectedVersion ?? 1,
          isNew: item.operation == 'create',
        );
    }
  }

  Future<void> _markEntitySynced(String entityType, String entityId) async {
    switch (entityType) {
      case 'group':
        await (db.update(db.groups)..where((t) => t.id.equals(entityId)))
            .write(const GroupsCompanion(syncStatus: Value('synced')));
      case 'expense':
        await (db.update(db.expenses)..where((t) => t.id.equals(entityId)))
            .write(const ExpensesCompanion(syncStatus: Value('synced')));
      case 'settlement':
        await (db.update(db.settlements)..where((t) => t.id.equals(entityId)))
            .write(const SettlementsCompanion(syncStatus: Value('synced')));
    }
  }

  Future<void> _markEntityConflict(String entityType, String entityId) async {
    switch (entityType) {
      case 'group':
        await (db.update(db.groups)..where((t) => t.id.equals(entityId)))
            .write(const GroupsCompanion(syncStatus: Value('conflict')));
      case 'expense':
        await (db.update(db.expenses)..where((t) => t.id.equals(entityId)))
            .write(const ExpensesCompanion(syncStatus: Value('conflict')));
      case 'settlement':
        await (db.update(db.settlements)..where((t) => t.id.equals(entityId)))
            .write(const SettlementsCompanion(syncStatus: Value('conflict')));
    }
  }

  Future<void> pullWorkspaceSnapshot(String userId) async {
    final r = remote;
    if (r == null || !r.isRemoteEnabled) return;
    final snapshot = await r.fetchWorkspaceSnapshot(userId);
    final activeGroupIds = snapshot.groups.map((g) => g.id).toSet();

    await db.transaction(() async {
      for (final bundle in snapshot.bundles) {
        await _persistGroupBundle(bundle);
      }

      // Mark locally cached synced memberships removed if no longer in server workspace.
      if (snapshot.isAuthoritative) {
        final localAccepted = await (db.select(db.groupMembers)
              ..where(
                (t) => t.userId.equals(userId) & t.status.equals('accepted'),
              ))
            .get();
        for (final m in localAccepted) {
          if (activeGroupIds.contains(m.groupId)) continue;
          final gRow = await (db.select(db.groups)
                ..where((t) => t.id.equals(m.groupId)))
              .getSingleOrNull();
          if (gRow != null && gRow.syncStatus == 'synced') {
            await (db.update(db.groupMembers)
                  ..where(
                    (t) =>
                        t.groupId.equals(m.groupId) & t.userId.equals(userId),
                  ))
                .write(
              GroupMembersCompanion(
                status: const Value('removed'),
                updatedAt: Value(DateTime.now().toUtc()),
              ),
            );
          }
        }
      }

      for (final inv in snapshot.incomingInvitations) {
        await _ensureIncomingInvitationParents(inv);
        await _upsertInvitationRow(inv);
      }
    });
  }

  Future<void> _ensureProfilePlaceholder(
    String userId, {
    String? username,
    String? displayName,
    DateTime? timestamp,
  }) async {
    final existing = await (db.select(db.profiles)
          ..where((t) => t.id.equals(userId)))
        .getSingleOrNull();
    if (existing != null) return;
    final ts = timestamp ?? DateTime.now().toUtc();
    await _upsertProfile(
      ProfileModel(
        id: userId,
        username: username ?? 'anggota',
        displayName: displayName ?? 'Anggota',
        createdAt: ts,
        updatedAt: ts,
      ),
    );
  }

  Future<void> _ensureIncomingInvitationParents(
    GroupInvitationModel inv,
  ) async {
    await _ensureProfilePlaceholder(
      inv.invitedBy,
      username: inv.invitedByUsername,
      displayName: inv.invitedByDisplayName,
      timestamp: inv.createdAt,
    );

    final invitedId = inv.invitedUserId;
    if (invitedId != null) {
      await _ensureProfilePlaceholder(
        invitedId,
        username: inv.invitedUsername ?? 'pengguna',
        displayName: inv.invitedDisplayName ?? 'Pengguna',
        timestamp: inv.createdAt,
      );
    }

    final groupExists = await (db.select(db.groups)
          ..where((t) => t.id.equals(inv.groupId)))
        .getSingleOrNull();
    if (groupExists == null) {
      await db.into(db.groups).insertOnConflictUpdate(
            GroupsCompanion.insert(
              id: inv.groupId,
              name: inv.groupName ?? 'Undangan grup',
              inviteCode: '',
              createdBy: inv.invitedBy,
              syncStatus: const Value('synced'),
              createdAt: inv.createdAt,
              updatedAt: inv.updatedAt,
            ),
          );
    }
  }

  Future<void> pullGroupBundle(String groupId) async {
    final r = remote;
    if (r == null || !r.isRemoteEnabled) return;
    final bundle = await r.fetchGroupBundle(groupId);
    await db.transaction(() async {
      await _persistGroupBundle(bundle);
    });
  }

  Future<void> _persistGroupBundle(GroupBundlePayload bundle) async {
    final g = bundle.group;

    // 1. Always upsert member profiles FIRST before any rows with foreign keys to profiles(id).
    for (final m in bundle.members) {
      await _upsertProfile(m.profile);
    }
    await _ensureProfilePlaceholder(g.createdBy, timestamp: g.createdAt);

    // 2. Insert group before group_members / invitations / expenses / settlements.
    await db.into(db.groups).insertOnConflictUpdate(
          GroupsCompanion.insert(
            id: g.id,
            name: g.name,
            currency: Value(g.currency),
            inviteCode: g.inviteCode,
            inviteCodeExpiresAt: Value(g.inviteCodeExpiresAt),
            createdBy: g.createdBy,
            version: Value(g.version),
            syncStatus: const Value('synced'),
            createdAt: g.createdAt,
            updatedAt: g.updatedAt,
          ),
        );

    for (final m in bundle.members) {
      await db.into(db.groupMembers).insertOnConflictUpdate(
            GroupMembersCompanion.insert(
              groupId: m.groupId,
              userId: m.userId,
              role: Value(m.role.value),
              status: Value(m.status.value),
              joinedAt: Value(m.joinedAt),
              updatedAt: m.updatedAt,
            ),
          );
    }

    for (final inv in bundle.invitations) {
      await _ensureProfilePlaceholder(
        inv.invitedBy,
        username: inv.invitedByUsername,
        displayName: inv.invitedByDisplayName,
        timestamp: inv.createdAt,
      );
      if (inv.invitedUserId != null) {
        await _ensureProfilePlaceholder(
          inv.invitedUserId!,
          username: inv.invitedUsername ?? 'pengguna',
          displayName: inv.invitedDisplayName ?? 'Pengguna',
          timestamp: inv.createdAt,
        );
      }
      await _upsertInvitationRow(inv);
    }

    for (final item in bundle.expenses) {
      final e = item.expense;
      await _ensureProfilePlaceholder(e.paidBy, timestamp: e.createdAt);
      await _ensureProfilePlaceholder(e.createdBy, timestamp: e.createdAt);
      await db.into(db.expenses).insertOnConflictUpdate(
            ExpensesCompanion.insert(
              id: e.id,
              groupId: e.groupId,
              title: e.title,
              amount: e.amount,
              paidBy: e.paidBy,
              createdBy: e.createdBy,
              splitMethod: Value(e.splitMethod.value),
              date: e.date,
              note: Value(e.note),
              version: Value(e.version),
              isDeleted: Value(e.isDeleted),
              syncStatus: const Value('synced'),
              createdAt: e.createdAt,
              updatedAt: e.updatedAt,
            ),
          );
      await (db.delete(db.expenseShares)
            ..where((t) => t.expenseId.equals(e.id)))
          .go();
      for (final s in item.shares) {
        await _ensureProfilePlaceholder(s.memberId, timestamp: e.createdAt);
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

    for (final st in bundle.settlements) {
      await _ensureProfilePlaceholder(st.fromMember, timestamp: st.createdAt);
      await _ensureProfilePlaceholder(st.toMember, timestamp: st.createdAt);
      await _ensureProfilePlaceholder(st.createdBy, timestamp: st.createdAt);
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
              syncStatus: const Value('synced'),
              createdAt: st.createdAt,
              updatedAt: st.updatedAt,
            ),
          );
    }
  }

  Future<void> _upsertProfile(ProfileModel p) async {
    await db.into(db.profiles).insertOnConflictUpdate(
          ProfilesCompanion.insert(
            id: p.id,
            username: p.username,
            displayName: p.displayName,
            avatarUrl: Value(p.avatarUrl),
            createdAt: p.createdAt,
            updatedAt: p.updatedAt,
          ),
        );
  }

  Future<void> _upsertInvitationRow(GroupInvitationModel inv) async {
    await db.into(db.groupInvitations).insertOnConflictUpdate(
          GroupInvitationsCompanion.insert(
            id: inv.id,
            groupId: inv.groupId,
            invitedUserId: Value(inv.invitedUserId),
            invitedBy: inv.invitedBy,
            method: Value(inv.method.value),
            status: Value(inv.status.value),
            expiresAt: Value(inv.expiresAt),
            createdAt: inv.createdAt,
            updatedAt: inv.updatedAt,
          ),
        );
  }

  Future<void> dismissConflict(String outboxId) async {
    final row = await (db.select(db.syncOutbox)
          ..where((t) => t.id.equals(outboxId)))
        .getSingleOrNull();
    if (row != null) {
      await _markEntitySynced(row.entityType, row.entityId);
      await (db.delete(db.syncOutbox)..where((t) => t.id.equals(outboxId))).go();
    }
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final remoteDataSourceProvider = Provider<RemoteDataSource?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return SupabaseRemoteDataSource(client);
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
  );
});

final pendingSyncCountProvider = StreamProvider<int>((ref) {
  return ref.watch(syncEngineProvider).watchPendingCount();
});

final isOnlineProvider = Provider<bool>((ref) {
  return ref.watch(connectivityProvider).isOnline;
});
