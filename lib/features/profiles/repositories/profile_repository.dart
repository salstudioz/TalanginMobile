import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/remote_data_source.dart';
import '../../../core/network/sync_engine.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/extensions/talangin_extensions.dart';
import '../models/profile_model.dart';

class ProfileRepository {
  ProfileRepository({
    required this.db,
    required this.remote,
  });

  final AppDatabase db;
  final RemoteDataSource? remote;

  bool get _hasRemote => remote != null && remote!.isRemoteEnabled;

  Future<ProfileModel?> getProfile(String userId) async {
    final row = await (db.select(db.profiles)
          ..where((t) => t.id.equals(userId)))
        .getSingleOrNull();
    return row == null ? null : _map(row);
  }

  Future<bool> isUsernameAvailable(
    String username, {
    String? excludeUserId,
  }) async {
    final clean = username.normalizedUsername;
    if (Validators.validateUsername(clean) != null) return false;

    if (_hasRemote) {
      return remote!.isUsernameAvailable(clean);
    }

    final existing = await (db.select(db.profiles)
          ..where((t) => t.username.lower().equals(clean)))
        .getSingleOrNull();
    if (existing == null) return true;
    return excludeUserId != null && existing.id == excludeUserId;
  }

  /// Case-insensitive username lookup.
  /// Strictly returns public profile fields ONLY — never returns email or private auth data.
  Future<List<ProfileModel>> searchByUsername({
    required String query,
    required String excludeUserId,
  }) async {
    final clean = query.normalizedUsername;
    if (clean.isEmpty) return const [];

    if (_hasRemote) {
      final results = await remote!.searchProfilesByUsername(clean);
      for (final p in results) {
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
      return results;
    }

    final rows = await (db.select(db.profiles)
          ..where(
            (t) =>
                t.username.lower().like('$clean%') &
                t.id.equals(excludeUserId).not(),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.username)])
          ..limit(20))
        .get();
    return rows.map(_map).toList();
  }

  Future<ProfileModel> updateProfile({
    required String userId,
    required String username,
    required String displayName,
    String? avatarUrl,
  }) async {
    final cleanUsername = username.normalizedUsername;
    final cleanName = displayName.trim();

    final uErr = Validators.validateUsername(cleanUsername);
    if (uErr != null) throw ValidationException(uErr);
    final nErr = Validators.validateDisplayName(cleanName);
    if (nErr != null) throw ValidationException(nErr);

    if (_hasRemote) {
      final updated = await remote!.updateProfile(
        userId: userId,
        username: cleanUsername,
        displayName: cleanName,
        avatarUrl: avatarUrl,
      );
      await db.into(db.profiles).insertOnConflictUpdate(
            ProfilesCompanion.insert(
              id: updated.id,
              username: updated.username,
              displayName: updated.displayName,
              avatarUrl: Value(updated.avatarUrl),
              createdAt: updated.createdAt,
              updatedAt: updated.updatedAt,
            ),
          );
      return updated;
    }

    final existing = await (db.select(db.profiles)
          ..where((t) => t.username.lower().equals(cleanUsername)))
        .getSingleOrNull();
    if (existing != null && existing.id != userId) {
      throw const ValidationException('Username sudah dipakai pengguna lain.');
    }

    final now = DateTime.now().toUtc();
    await (db.update(db.profiles)..where((t) => t.id.equals(userId))).write(
      ProfilesCompanion(
        username: Value(cleanUsername),
        displayName: Value(cleanName),
        avatarUrl: Value(avatarUrl),
        updatedAt: Value(now),
      ),
    );
    final row = await (db.select(db.profiles)
          ..where((t) => t.id.equals(userId)))
        .getSingle();
    return _map(row);
  }

  ProfileModel _map(Profile row) {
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

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(remoteDataSourceProvider),
  );
});

