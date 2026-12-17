import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talangin/core/database/app_database.dart';
import 'package:talangin/core/database/local_seed_service.dart';
import 'package:talangin/core/errors/app_exception.dart';
import 'package:talangin/core/network/remote_data_source.dart';
import 'package:talangin/core/network/sync_engine.dart';
import 'package:talangin/features/auth/repositories/auth_repository.dart';
import 'package:talangin/features/balances/domain/balance_calculator.dart';
import 'package:talangin/features/expenses/models/expense_models.dart';
import 'package:talangin/features/expenses/repositories/expense_repository.dart';
import 'package:talangin/features/groups/models/group_models.dart';
import 'package:talangin/features/groups/repositories/group_repository.dart';
import 'package:talangin/features/invitations/models/invitation_models.dart';
import 'package:talangin/features/invitations/repositories/invitation_repository.dart';
import 'package:talangin/features/members/models/member_models.dart';
import 'package:talangin/features/members/repositories/member_repository.dart';
import 'package:talangin/features/profiles/models/profile_model.dart';
import 'package:talangin/features/profiles/repositories/profile_repository.dart';
import 'package:talangin/features/settlements/repositories/settlement_repository.dart';
import 'package:talangin/shared/enums/talangin_enums.dart';

class _FakeSyncRemote implements RemoteDataSource {
  bool failWithConflictOnUpdate = false;
  int createdExpenseCount = 0;
  int updatedExpenseCount = 0;
  UserWorkspaceSnapshot? nextSnapshot;

  @override
  bool get isRemoteEnabled => true;

  @override
  Future<ExpenseWithShares> createExpense({
    required ExpenseModel expense,
    required List<ExpenseShareModel> shares,
  }) async {
    createdExpenseCount++;
    return ExpenseWithShares(expense: expense, shares: shares);
  }

  @override
  Future<ExpenseWithShares> updateExpense({
    required ExpenseModel expense,
    required List<ExpenseShareModel> shares,
    required int expectedVersion,
  }) async {
    if (failWithConflictOnUpdate) {
      throw const SyncConflictException('Remote version mismatch');
    }
    updatedExpenseCount++;
    return ExpenseWithShares(
      expense: expense.copyWith(version: expectedVersion + 1),
      shares: shares,
    );
  }

  @override
  Future<UserWorkspaceSnapshot> fetchWorkspaceSnapshot(String userId) async {
    return nextSnapshot ??
        const UserWorkspaceSnapshot(
          groups: [],
          incomingInvitations: [],
          bundles: [],
        );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppDatabase db;
  late SyncEngine syncEngine;
  late AuthRepository authRepo;
  late ProfileRepository profileRepo;
  late GroupRepository groupRepo;
  late MemberRepository memberRepo;
  late InvitationRepository invitationRepo;
  late ExpenseRepository expenseRepo;
  late SettlementRepository settlementRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    syncEngine = SyncEngine(db: db, remote: null);
    authRepo = AuthRepository(db: db, remote: null, syncEngine: syncEngine);
    profileRepo = ProfileRepository(db: db, remote: null);
    groupRepo = GroupRepository(db: db, remote: null, syncEngine: syncEngine);
    memberRepo = MemberRepository(db: db, remote: null);
    invitationRepo = InvitationRepository(db: db, remote: null);
    expenseRepo = ExpenseRepository(
      db: db,
      remote: null,
      syncEngine: syncEngine,
    );
    settlementRepo = SettlementRepository(
      db: db,
      remote: null,
      syncEngine: syncEngine,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('Scenario 5 & 9: Editing recalculates balances & concurrent stale version throws SyncConflictException', () async {
    await LocalSeedService.seedBlueprintWorkspace(db);
    final initialExpenses = await expenseRepo
        .watchGroupExpenses(
          groupId: LocalSeedService.bandungGroupId,
          actorUserId: LocalSeedService.andiId,
        )
        .first;
    final tiket = initialExpenses.firstWhere((e) => e.expense.title == 'Tiket masuk');

    // Member A updates Tiket masuk from 200k to 240k (version 1 -> 2)
    final updated = await expenseRepo.updateExpense(
      expenseId: tiket.expense.id,
      actorUserId: LocalSeedService.andiId,
      expectedVersion: 1,
      title: 'Tiket masuk VIP',
      amount: 240000,
      paidBy: LocalSeedService.andiId,
      splitMethod: SplitMethod.equal,
      sharesByMember: {
        LocalSeedService.andiId: 0,
        LocalSeedService.bimaId: 0,
        LocalSeedService.citraId: 0,
        LocalSeedService.dimasId: 0,
      },
      date: tiket.expense.date,
    );
    expect(updated.expense.version, 2);

    // Recalculate balance -> total 600k (150k each), Andi paid 240k -> +90k
    final members = await memberRepo
        .watchGroupMembers(
          groupId: LocalSeedService.bandungGroupId,
          actorUserId: LocalSeedService.andiId,
        )
        .first;
    final afterEditExpenses = await expenseRepo
        .watchGroupExpenses(
          groupId: LocalSeedService.bandungGroupId,
          actorUserId: LocalSeedService.andiId,
        )
        .first;
    final summary = BalanceCalculator.calculate(
      groupId: LocalSeedService.bandungGroupId,
      members: members,
      expenses: afterEditExpenses,
      settlements: const [],
    );
    expect(summary.totalGroupExpense, 600000);
    expect(summary.balanceFor(LocalSeedService.andiId)!.netBalance, 90000);

    // Another admin tries concurrent update with stale expectedVersion=1 -> conflict
    await expectLater(
      () => expenseRepo.updateExpense(
        expenseId: tiket.expense.id,
        actorUserId: LocalSeedService.andiId,
        expectedVersion: 1,
        title: 'Concurrent edit',
        amount: 210000,
        paidBy: LocalSeedService.andiId,
        splitMethod: SplitMethod.equal,
        sharesByMember: {LocalSeedService.andiId: 0},
        date: tiket.expense.date,
      ),
      throwsA(isA<SyncConflictException>()),
    );
  });

  test('Scenario 7: Declined and expired invitations cannot grant membership', () async {
    await LocalSeedService.seedBlueprintWorkspace(db);

    // Andi declines Kontrakan Dago invitation
    await invitationRepo.respondToInvitation(
      invitationId: '30000000-0000-4000-8000-000000000001',
      actorUserId: LocalSeedService.andiId,
      accept: false,
    );
    expect(
      await memberRepo.isAcceptedMember(
        groupId: LocalSeedService.kontrakanGroupId,
        userId: LocalSeedService.andiId,
      ),
      isFalse,
    );

    // Expired invitation throws InvitationExpiredException
    final expiredInv = await invitationRepo.inviteByUsername(
      groupId: LocalSeedService.bandungGroupId,
      actorUserId: LocalSeedService.andiId,
      username: 'eka',
      expiresIn: const Duration(seconds: -10),
    );
    await expectLater(
      () => invitationRepo.respondToInvitation(
        invitationId: expiredInv.id,
        actorUserId: LocalSeedService.ekaId,
        accept: true,
      ),
      throwsA(isA<InvitationExpiredException>()),
    );
  });

  test('Scenario 8: Non-member cannot read group, members, expenses, or settlements & RBAC blocks editing others', () async {
    await LocalSeedService.seedBlueprintWorkspace(db);

    // Eka is NOT a member of Bandung group
    await expectLater(
      () => groupRepo.getGroupAuthorized(
        groupId: LocalSeedService.bandungGroupId,
        actorUserId: LocalSeedService.ekaId,
      ),
      throwsA(isA<ForbiddenException>()),
    );
    await expectLater(
      () => expenseRepo
          .watchGroupExpenses(
            groupId: LocalSeedService.bandungGroupId,
            actorUserId: LocalSeedService.ekaId,
          )
          .first,
      throwsA(isA<ForbiddenException>()),
    );
    await expectLater(
      () => settlementRepo
          .watchGroupSettlements(
            groupId: LocalSeedService.bandungGroupId,
            actorUserId: LocalSeedService.ekaId,
          )
          .first,
      throwsA(isA<ForbiddenException>()),
    );

    // Member Bima (non-admin) cannot edit Andi's expense
    final expenses = await expenseRepo
        .watchGroupExpenses(
          groupId: LocalSeedService.bandungGroupId,
          actorUserId: LocalSeedService.bimaId,
        )
        .first;
    final andiExpense =
        expenses.firstWhere((e) => e.expense.createdBy == LocalSeedService.andiId);
    await expectLater(
      () => expenseRepo.updateExpense(
        expenseId: andiExpense.expense.id,
        actorUserId: LocalSeedService.bimaId,
        expectedVersion: 1,
        title: 'Unauthorized edit',
        amount: 200000,
        paidBy: LocalSeedService.andiId,
        splitMethod: SplitMethod.equal,
        sharesByMember: {LocalSeedService.andiId: 0},
        date: andiExpense.expense.date,
      ),
      throwsA(isA<ForbiddenException>()),
    );
  });

  test('Scenario 10: Offline mutation queues in SyncOutbox and syncs when back online', () async {
    final fakeRemote = _FakeSyncRemote();
    final remoteSync = SyncEngine(db: db, remote: fakeRemote);
    final offlineExpenseRepo = ExpenseRepository(
      db: db,
      remote: fakeRemote,
      syncEngine: remoteSync,
    );

    await LocalSeedService.seedBlueprintWorkspace(db);

    final created = await offlineExpenseRepo.createExpense(
      groupId: LocalSeedService.bandungGroupId,
      actorUserId: LocalSeedService.andiId,
      title: 'Kopi sore (offline)',
      amount: 60000,
      paidBy: LocalSeedService.andiId,
      splitMethod: SplitMethod.equal,
      sharesByMember: {
        LocalSeedService.andiId: 0,
        LocalSeedService.bimaId: 0,
      },
      date: DateTime.now(),
      isOnline: false,
    );
    expect(created.expense.syncStatus, SyncStatus.pending);
    expect(await remoteSync.pendingCount(), 1);

    // Reconnect and flush
    final syncResult = await remoteSync.flushOutbox(
      isOnline: true,
      activeUserId: LocalSeedService.andiId,
    );
    expect(syncResult.pushedCount, 1);
    expect(syncResult.conflictCount, 0);
    expect(fakeRemote.createdExpenseCount, 1);
    expect(await remoteSync.pendingCount(), 0);

    final refreshed = await offlineExpenseRepo.getExpense(
      expenseId: created.expense.id,
      actorUserId: LocalSeedService.andiId,
    );
    expect(refreshed.expense.syncStatus, SyncStatus.synced);
  });

  test('Member removal rule: blocks removal with transactions, supports archive and reassignment', () async {
    await LocalSeedService.seedBlueprintWorkspace(db);

    await expectLater(
      () => memberRepo.removeOrArchiveMember(
        groupId: LocalSeedService.bandungGroupId,
        actorUserId: LocalSeedService.andiId,
        targetUserId: LocalSeedService.dimasId,
      ),
      throwsA(isA<MemberHasTransactionsException>()),
    );

    final archived = await memberRepo.removeOrArchiveMember(
      groupId: LocalSeedService.bandungGroupId,
      actorUserId: LocalSeedService.andiId,
      targetUserId: LocalSeedService.dimasId,
      archive: true,
    );
    expect(archived, 'archived');

    // Balances still include archived member Dimas accurately (-60k)
    final members = await memberRepo
        .watchGroupMembers(
          groupId: LocalSeedService.bandungGroupId,
          actorUserId: LocalSeedService.andiId,
        )
        .first;
    final expenses = await expenseRepo
        .watchGroupExpenses(
          groupId: LocalSeedService.bandungGroupId,
          actorUserId: LocalSeedService.andiId,
        )
        .first;
    final summary = BalanceCalculator.calculate(
      groupId: LocalSeedService.bandungGroupId,
      members: members,
      expenses: expenses,
      settlements: const [],
    );
    expect(summary.balanceFor(LocalSeedService.dimasId)!.netBalance, -60000);
  });

  test('Username uniqueness and email privacy on search', () async {
    await authRepo.signUp(
      email: 'rahasia@contoh.id',
      password: 'password123',
      username: 'Rina_01',
      displayName: 'Rina',
    );
    await expectLater(
      () => authRepo.signUp(
        email: 'lain@contoh.id',
        password: 'password123',
        username: 'rina_01',
        displayName: 'Rina Lain',
      ),
      throwsA(isA<ValidationException>()),
    );

    final results = await profileRepo.searchByUsername(
      query: 'rina',
      excludeUserId: 'someone-else',
    );
    expect(results.single.username, 'rina_01');
    expect(results.single, isA<ProfileModel>());
  });

  test('pullWorkspaceSnapshot caches incoming invitation for unjoined group without FK error', () async {
    final fakeRemote = _FakeSyncRemote();
    final remoteSync = SyncEngine(db: db, remote: fakeRemote);
    final invRepo = InvitationRepository(
      db: db,
      remote: fakeRemote,
      syncEngine: remoteSync,
    );
    final now = DateTime.now().toUtc();
    fakeRemote.nextSnapshot = UserWorkspaceSnapshot(
      groups: const [],
      bundles: const [],
      incomingInvitations: [
        GroupInvitationModel(
          id: 'inv-remote-1',
          groupId: 'grp-remote-1',
          groupName: 'Trip Bali',
          invitedUserId: 'user-b',
          invitedBy: 'user-a',
          invitedByUsername: 'andi',
          invitedByDisplayName: 'Andi',
          method: InvitationMethod.username,
          status: InvitationStatus.pending,
          expiresAt: now.add(const Duration(days: 7)),
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );

    await remoteSync.pullWorkspaceSnapshot('user-b');
    final incoming = await invRepo.watchIncomingInvitations('user-b').first;
    expect(incoming.length, 1);
    expect(incoming.single.groupName, 'Trip Bali');
    expect(incoming.single.invitedByUsername, 'andi');
  });

  test('deleteGroup requires admin role and cascades local cleanup', () async {
    await LocalSeedService.seedBlueprintWorkspace(db);

    await expectLater(
      () => groupRepo.deleteGroup(
        groupId: LocalSeedService.bandungGroupId,
        actorUserId: LocalSeedService.bimaId,
      ),
      throwsA(isA<ForbiddenException>()),
    );

    await groupRepo.deleteGroup(
      groupId: LocalSeedService.bandungGroupId,
      actorUserId: LocalSeedService.andiId,
    );

    final remaining = await groupRepo
        .watchAcceptedGroupsForUser(LocalSeedService.andiId)
        .first;
    expect(remaining, isEmpty);
  });

  test('pullWorkspaceSnapshot persists group bundle created by another user without FK error', () async {
    final fakeRemote = _FakeSyncRemote();
    final remoteSync = SyncEngine(db: db, remote: fakeRemote);
    final now = DateTime.now().toUtc();
    const creatorId = 'creator-1';
    const joinerId = 'joiner-2';
    const grpId = 'grp-simulasi';

    final creatorProfile = ProfileModel(
      id: creatorId,
      username: 'creator',
      displayName: 'Creator',
      createdAt: now,
      updatedAt: now,
    );
    final joinerProfile = ProfileModel(
      id: joinerId,
      username: 'tita',
      displayName: 'Tita',
      createdAt: now,
      updatedAt: now,
    );
    final remoteGroup = GroupModel(
      id: grpId,
      name: 'simulasi',
      currency: 'IDR',
      inviteCode: '5XAZFGUB',
      inviteCodeExpiresAt: now.add(const Duration(days: 14)),
      createdBy: creatorId,
      version: 3,
      createdAt: now,
      updatedAt: now,
    );

    fakeRemote.nextSnapshot = UserWorkspaceSnapshot(
      isAuthoritative: true,
      groups: [remoteGroup],
      incomingInvitations: const [],
      bundles: [
        GroupBundlePayload(
          group: remoteGroup,
          members: [
            GroupMemberModel(
              groupId: grpId,
              userId: creatorId,
              role: MemberRole.admin,
              status: MembershipStatus.accepted,
              joinedAt: now,
              updatedAt: now,
              profile: creatorProfile,
            ),
            GroupMemberModel(
              groupId: grpId,
              userId: joinerId,
              role: MemberRole.member,
              status: MembershipStatus.accepted,
              joinedAt: now,
              updatedAt: now,
              profile: joinerProfile,
            ),
          ],
          invitations: const [],
          expenses: const [],
          settlements: const [],
        ),
      ],
    );

    await remoteSync.pullWorkspaceSnapshot(joinerId);
    final groups = await groupRepo.watchAcceptedGroupsForUser(joinerId).first;
    expect(groups.length, 1);
    expect(groups.single.name, 'simulasi');
  });

  test('signIn supports email, username, and @username', () async {
    await authRepo.signUp(
      email: 'tita@a.com',
      password: 'password123',
      username: 'tita',
      displayName: 'Tita',
    );
    await authRepo.signOut();

    final byUsername = await authRepo.signIn(
      email: 'tita',
      password: 'password123',
    );
    expect(byUsername.profile.username, 'tita');

    await authRepo.signOut();
    final byAtUsername = await authRepo.signIn(
      email: '@Tita',
      password: 'password123',
    );
    expect(byAtUsername.profile.username, 'tita');

    await authRepo.signOut();
    final byEmail = await authRepo.signIn(
      email: 'tita@a.com',
      password: 'password123',
    );
    expect(byEmail.profile.username, 'tita');
  });

  test('changePassword verifies current password and updates credential', () async {
    final session = await authRepo.signUp(
      email: 'ubah@contoh.id',
      password: 'password123',
      username: 'ubah_user',
      displayName: 'Ubah User',
    );

    await expectLater(
      () => authRepo.changePassword(
        userId: session.userId,
        currentPassword: 'wrongpassword',
        newPassword: 'newpassword1',
      ),
      throwsA(isA<UnauthorizedException>()),
    );

    await authRepo.changePassword(
      userId: session.userId,
      currentPassword: 'password123',
      newPassword: 'newpassword1',
    );
    await authRepo.signOut();

    await expectLater(
      () => authRepo.signIn(email: 'ubah_user', password: 'password123'),
      throwsA(isA<UnauthorizedException>()),
    );
    final updated = await authRepo.signIn(
      email: 'ubah_user',
      password: 'newpassword1',
    );
    expect(updated.userId, session.userId);
  });

  test('deleteAccount erases credentials & anonymizes active shared ledger', () async {
    await LocalSeedService.seedBlueprintWorkspace(db);

    await expectLater(
      () => authRepo.deleteAccount(
        userId: LocalSeedService.andiId,
        currentPassword: 'wrong',
      ),
      throwsA(isA<UnauthorizedException>()),
    );

    await authRepo.deleteAccount(
      userId: LocalSeedService.andiId,
      currentPassword: 'talangin123',
    );

    // Deleted account can no longer sign in
    await expectLater(
      () => authRepo.signIn(email: 'andi@talangin.id', password: 'talangin123'),
      throwsA(isA<UnauthorizedException>()),
    );

    // Shared group balances remain intact and another admin was promoted
    final bimaGroups = await groupRepo
        .watchAcceptedGroupsForUser(LocalSeedService.bimaId)
        .first;
    expect(
      bimaGroups.any((g) => g.id == LocalSeedService.bandungGroupId),
      isTrue,
    );
    final members = await memberRepo
        .watchGroupMembers(
          groupId: LocalSeedService.bandungGroupId,
          actorUserId: LocalSeedService.bimaId,
        )
        .first;
    expect(members.any((m) => m.isAdmin && m.userId != LocalSeedService.andiId), isTrue);
  });
}
