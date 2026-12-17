import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/local_seed_service.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/remote_data_source.dart';
import '../../../core/network/sync_engine.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/extensions/talangin_extensions.dart';
import '../../profiles/models/profile_model.dart';
import '../models/auth_models.dart';

class AuthRepository {
  AuthRepository({
    required this.db,
    required this.remote,
    required this.syncEngine,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;
  final SyncEngine syncEngine;
  static const _uuid = Uuid();

  bool get isRemoteEnabled => remote != null && remote!.isRemoteEnabled;

  Future<AuthSessionModel?> restoreSession() async {
    if (isRemoteEnabled) {
      final remoteSession = await remote!.restoreSession();
      if (remoteSession != null) {
        await _cacheProfile(remoteSession.profile);
        await syncEngine.pullWorkspaceSnapshot(remoteSession.userId);
        return remoteSession;
      }
      return null;
    }

    final activeAccount = await (db.select(db.localAccounts)
          ..where((t) => t.isActive.equals(true))
          ..limit(1))
        .getSingleOrNull();
    if (activeAccount == null) return null;

    final profileRow = await (db.select(db.profiles)
          ..where((t) => t.id.equals(activeAccount.userId)))
        .getSingleOrNull();
    if (profileRow == null) return null;

    return AuthSessionModel(
      userId: activeAccount.userId,
      email: activeAccount.email,
      profile: _mapProfile(profileRow),
      isRemoteAuthenticated: false,
    );
  }

  Future<AuthSessionModel> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanUsername = username.normalizedUsername;
    final cleanName = displayName.trim();

    final emailErr = Validators.validateEmail(cleanEmail);
    if (emailErr != null) throw ValidationException(emailErr);
    final passErr = Validators.validatePassword(password);
    if (passErr != null) throw ValidationException(passErr);
    final userErr = Validators.validateUsername(cleanUsername);
    if (userErr != null) throw ValidationException(userErr);
    final nameErr = Validators.validateDisplayName(cleanName);
    if (nameErr != null) throw ValidationException(nameErr);

    if (isRemoteEnabled) {
      final session = await remote!.signUp(
        email: cleanEmail,
        password: password,
        username: cleanUsername,
        displayName: cleanName,
      );
      await _cacheProfile(session.profile);
      await syncEngine.pullWorkspaceSnapshot(session.userId);
      return session;
    }

    // Local SQLite registration
    final existingUsername = await (db.select(db.profiles)
          ..where((t) => t.username.lower().equals(cleanUsername)))
        .getSingleOrNull();
    if (existingUsername != null) {
      throw const ValidationException('Username sudah dipakai pengguna lain.');
    }

    final existingEmail = await (db.select(db.localAccounts)
          ..where((t) => t.email.lower().equals(cleanEmail)))
        .getSingleOrNull();
    if (existingEmail != null) {
      throw const ValidationException('Email sudah terdaftar.');
    }

    final userId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final profile = ProfileModel(
      id: userId,
      username: cleanUsername,
      displayName: cleanName,
      createdAt: now,
      updatedAt: now,
    );

    await db.transaction(() async {
      await db.update(db.localAccounts).write(
            const LocalAccountsCompanion(isActive: Value(false)),
          );
      await _cacheProfile(profile);
      await db.into(db.localAccounts).insert(
            LocalAccountsCompanion.insert(
              userId: userId,
              email: cleanEmail,
              passwordHash: LocalSeedService.hashPassword(password),
              isActive: const Value(true),
              createdAt: now,
            ),
          );
    });

    return AuthSessionModel(
      userId: userId,
      email: cleanEmail,
      profile: profile,
      isRemoteAuthenticated: false,
    );
  }

  Future<AuthSessionModel> signIn({
    required String email,
    required String password,
  }) async {
    final cleanInput = email.trim();
    final inputErr = Validators.validateEmailOrUsername(cleanInput);
    if (inputErr != null) throw ValidationException(inputErr);
    if (password.isEmpty) {
      throw const ValidationException('Kata sandi wajib diisi.');
    }

    if (isRemoteEnabled) {
      final session = await remote!.signIn(
        email: cleanInput,
        password: password,
      );
      await _cacheProfile(session.profile);
      await syncEngine.pullWorkspaceSnapshot(session.userId);
      return session;
    }

    LocalAccount? account;
    if (Validators.isEmail(cleanInput)) {
      account = await (db.select(db.localAccounts)
            ..where((t) => t.email.lower().equals(cleanInput.toLowerCase())))
          .getSingleOrNull();
    } else {
      final cleanUsername = cleanInput.normalizedUsername;
      final profileByUsername = await (db.select(db.profiles)
            ..where((t) => t.username.lower().equals(cleanUsername)))
          .getSingleOrNull();
      if (profileByUsername != null) {
        account = await (db.select(db.localAccounts)
              ..where((t) => t.userId.equals(profileByUsername.id)))
            .getSingleOrNull();
      }
    }

    final verifiedAccount = account;
    if (verifiedAccount == null ||
        verifiedAccount.passwordHash != LocalSeedService.hashPassword(password)) {
      throw const UnauthorizedException(
        'Email/username atau kata sandi salah.',
      );
    }

    final profileRow = await (db.select(db.profiles)
          ..where((t) => t.id.equals(verifiedAccount.userId)))
        .getSingle();

    await db.transaction(() async {
      await db.update(db.localAccounts).write(
            const LocalAccountsCompanion(isActive: Value(false)),
          );
      await (db.update(db.localAccounts)
            ..where((t) => t.userId.equals(verifiedAccount.userId)))
          .write(const LocalAccountsCompanion(isActive: Value(true)));
    });

    return AuthSessionModel(
      userId: verifiedAccount.userId,
      email: verifiedAccount.email,
      profile: _mapProfile(profileRow),
      isRemoteAuthenticated: false,
    );
  }

  Future<void> signOut() async {
    if (isRemoteEnabled) {
      await remote!.signOut();
      await _clearLocalCache();
      return;
    }
    await db.update(db.localAccounts).write(
          const LocalAccountsCompanion(isActive: Value(false)),
        );
  }

  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (currentPassword.isEmpty) {
      throw const ValidationException('Kata sandi saat ini wajib diisi.');
    }
    final passErr = Validators.validatePassword(newPassword);
    if (passErr != null) throw ValidationException(passErr);
    if (currentPassword == newPassword) {
      throw const ValidationException(
        'Kata sandi baru harus berbeda dari kata sandi saat ini.',
      );
    }

    if (isRemoteEnabled) {
      await remote!.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return;
    }

    final acc = await (db.select(db.localAccounts)
          ..where((t) => t.userId.equals(userId)))
        .getSingleOrNull();
    if (acc == null ||
        acc.passwordHash != LocalSeedService.hashPassword(currentPassword)) {
      throw const UnauthorizedException('Kata sandi saat ini salah.');
    }

    await (db.update(db.localAccounts)..where((t) => t.userId.equals(userId)))
        .write(
      LocalAccountsCompanion(
        passwordHash: Value(LocalSeedService.hashPassword(newPassword)),
      ),
    );
  }

  Future<void> deleteAccount({
    required String userId,
    required String currentPassword,
  }) async {
    if (currentPassword.isEmpty) {
      throw const ValidationException(
        'Masukkan kata sandi saat ini untuk mengonfirmasi penghapusan akun.',
      );
    }

    if (isRemoteEnabled) {
      await remote!.deleteAccount(currentPassword: currentPassword);
      await _clearLocalCache();
      return;
    }

    final acc = await (db.select(db.localAccounts)
          ..where((t) => t.userId.equals(userId)))
        .getSingleOrNull();
    if (acc == null ||
        acc.passwordHash != LocalSeedService.hashPassword(currentPassword)) {
      throw const UnauthorizedException('Kata sandi saat ini salah.');
    }

    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.delete(db.groupInvitations)
            ..where((t) => t.invitedUserId.equals(userId)))
          .go();

      final memberRows = await (db.select(db.groupMembers)
            ..where((t) => t.userId.equals(userId)))
          .get();
      final createdGroupRows = await (db.select(db.groups)
            ..where((t) => t.createdBy.equals(userId)))
          .get();
      final affectedGroupIds = {
        for (final m in memberRows) m.groupId,
        for (final g in createdGroupRows) g.id,
      };

      for (final groupId in affectedGroupIds) {
        final otherMembers = await (db.select(db.groupMembers)
              ..where(
                (t) =>
                    t.groupId.equals(groupId) &
                    t.userId.equals(userId).not() &
                    t.status.equals('accepted'),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.joinedAt)]))
            .get();

        if (otherMembers.isEmpty) {
          await (db.delete(db.syncOutbox)
                ..where((t) => t.groupId.equals(groupId)))
              .go();
          await (db.delete(db.groups)..where((t) => t.id.equals(groupId))).go();
        } else {
          final hasOtherAdmin = otherMembers.any((m) => m.role == 'admin');
          final nextAdminId = hasOtherAdmin
              ? otherMembers.firstWhere((m) => m.role == 'admin').userId
              : otherMembers.first.userId;

          if (!hasOtherAdmin) {
            await (db.update(db.groupMembers)
                  ..where(
                    (t) =>
                        t.groupId.equals(groupId) & t.userId.equals(nextAdminId),
                  ))
                .write(
              GroupMembersCompanion(
                role: const Value('admin'),
                updatedAt: Value(now),
              ),
            );
          }

          await (db.update(db.groups)
                ..where(
                  (t) => t.id.equals(groupId) & t.createdBy.equals(userId),
                ))
              .write(
            GroupsCompanion(
              createdBy: Value(nextAdminId),
              updatedAt: Value(now),
            ),
          );

          await (db.update(db.groupInvitations)
                ..where(
                  (t) =>
                      t.groupId.equals(groupId) & t.invitedBy.equals(userId),
                ))
              .write(
            GroupInvitationsCompanion(
              invitedBy: Value(nextAdminId),
              updatedAt: Value(now),
            ),
          );
        }
      }

      await (db.delete(db.localAccounts)..where((t) => t.userId.equals(userId)))
          .go();

      final hasExpenses = await (db.select(db.expenses)
            ..where((t) => t.paidBy.equals(userId) | t.createdBy.equals(userId))
            ..limit(1))
          .getSingleOrNull();
      final hasShares = await (db.select(db.expenseShares)
            ..where((t) => t.memberId.equals(userId))
            ..limit(1))
          .getSingleOrNull();
      final hasSettlements = await (db.select(db.settlements)
            ..where(
              (t) =>
                  t.fromMember.equals(userId) |
                  t.toMember.equals(userId) |
                  t.createdBy.equals(userId),
            )
            ..limit(1))
          .getSingleOrNull();

      if (hasExpenses != null || hasShares != null || hasSettlements != null) {
        await (db.update(db.groupMembers)
              ..where((t) => t.userId.equals(userId)))
            .write(
          GroupMembersCompanion(
            status: const Value('archived'),
            role: const Value('member'),
            updatedAt: Value(now),
          ),
        );
        final shortId = userId.replaceAll('-', '').padRight(10, '0').substring(0, 10);
        await (db.update(db.profiles)..where((t) => t.id.equals(userId))).write(
          ProfilesCompanion(
            username: Value('deleted_$shortId'),
            displayName: const Value('Akun dihapus'),
            avatarUrl: const Value(null),
            updatedAt: Value(now),
          ),
        );
      } else {
        await (db.delete(db.groupMembers)..where((t) => t.userId.equals(userId)))
            .go();
        await (db.delete(db.profiles)..where((t) => t.id.equals(userId))).go();
      }
    });
  }

  Future<void> _clearLocalCache() async {
    await db.transaction(() async {
      await db.delete(db.syncOutbox).go();
      await db.delete(db.expenseShares).go();
      await db.delete(db.expenses).go();
      await db.delete(db.settlements).go();
      await db.delete(db.groupInvitations).go();
      await db.delete(db.groupMembers).go();
      await db.delete(db.groups).go();
      await db.delete(db.localAccounts).go();
      await db.delete(db.profiles).go();
    });
  }

  Future<AuthSessionModel> seedAndSignInDemo() async {
    final andiId = await LocalSeedService.seedBlueprintWorkspace(db);
    await db.transaction(() async {
      await db.update(db.localAccounts).write(
            const LocalAccountsCompanion(isActive: Value(false)),
          );
      await (db.update(db.localAccounts)
            ..where((t) => t.userId.equals(andiId)))
          .write(const LocalAccountsCompanion(isActive: Value(true)));
    });
    final session = await restoreSession();
    if (session == null) {
      throw const NotFoundException('Gagal memuat akun contoh.');
    }
    return session;
  }

  Future<List<ProfileModel>> listLocalProfiles() async {
    if (isRemoteEnabled) return const [];
    final rows = await (db.select(db.profiles)
          ..orderBy([(t) => OrderingTerm.asc(t.username)]))
        .get();
    return rows.map(_mapProfile).toList();
  }

  Future<AuthSessionModel> switchLocalAccount(String userId) async {
    if (isRemoteEnabled) {
      throw const ForbiddenException(
        'Penggantian akun cepat hanya tersedia di mode lokal.',
      );
    }
    final acc = await (db.select(db.localAccounts)
          ..where((t) => t.userId.equals(userId)))
        .getSingleOrNull();
    if (acc == null) {
      throw const NotFoundException('Akun lokal tidak ditemukan.');
    }
    final profileRow = await (db.select(db.profiles)
          ..where((t) => t.id.equals(userId)))
        .getSingle();

    await db.transaction(() async {
      await db.update(db.localAccounts).write(
            const LocalAccountsCompanion(isActive: Value(false)),
          );
      await (db.update(db.localAccounts)
            ..where((t) => t.userId.equals(userId)))
          .write(const LocalAccountsCompanion(isActive: Value(true)));
    });

    return AuthSessionModel(
      userId: userId,
      email: acc.email,
      profile: _mapProfile(profileRow),
      isRemoteAuthenticated: false,
    );
  }

  Future<void> _cacheProfile(ProfileModel profile) async {
    await db.into(db.profiles).insertOnConflictUpdate(
          ProfilesCompanion.insert(
            id: profile.id,
            username: profile.username,
            displayName: profile.displayName,
            avatarUrl: Value(profile.avatarUrl),
            createdAt: profile.createdAt,
            updatedAt: profile.updatedAt,
          ),
        );
  }

  ProfileModel _mapProfile(Profile row) {
    return ProfileModel(
      id: row.id,
      username: row.username,
      displayName: row.displayName,
      avatarUrl: row.avatarUrl,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
});

