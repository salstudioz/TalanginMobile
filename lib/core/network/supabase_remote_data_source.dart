import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/models/auth_models.dart';
import '../../features/expenses/models/expense_models.dart';
import '../../features/groups/models/group_models.dart';
import '../../features/invitations/models/invitation_models.dart';
import '../../features/members/models/member_models.dart';
import '../../features/profiles/models/profile_model.dart';
import '../../features/settlements/models/settlement_models.dart';
import '../../shared/enums/talangin_enums.dart';
import '../../shared/extensions/talangin_extensions.dart';
import '../errors/app_exception.dart';
import '../utils/validators.dart';
import 'remote_data_source.dart';

class SupabaseRemoteDataSource implements RemoteDataSource {
  SupabaseRemoteDataSource(this._client);

  final SupabaseClient _client;

  @override
  bool get isRemoteEnabled => true;

  Never _rethrowMapped(Object error) {
    if (error is AppException) throw error;
    if (error is PostgrestException) {
      final msg = error.message;
      if (msg.contains('CONFLICT:')) {
        throw SyncConflictException(msg.split('CONFLICT:').last.trim());
      }
      if (msg.contains('FORBIDDEN:')) {
        throw ForbiddenException(msg.split('FORBIDDEN:').last.trim());
      }
      if (msg.contains('EXPIRED:')) {
        throw InvitationExpiredException(msg.split('EXPIRED:').last.trim());
      }
      if (msg.contains('HAS_TRANSACTIONS:')) {
        throw MemberHasTransactionsException(
          msg.split('HAS_TRANSACTIONS:').last.trim(),
        );
      }
      if (msg.contains('NOT_FOUND:')) {
        throw NotFoundException(msg.split('NOT_FOUND:').last.trim());
      }
      if (msg.contains('VALIDATION:')) {
        throw ValidationException(msg.split('VALIDATION:').last.trim());
      }
      if (msg.contains('UNAUTHORIZED:')) {
        throw UnauthorizedException(msg.split('UNAUTHORIZED:').last.trim());
      }
      if (error.code == '23505') {
        throw const ValidationException('Data sudah terdaftar (duplikat).');
      }
      if (error.code == '42501') {
        throw const ForbiddenException();
      }
      throw ValidationException(msg);
    }
    if (error is AuthException) {
      throw UnauthorizedException(_mapAuthErrorMessage(error.message));
    }
    throw ValidationException(error.toString());
  }

  String _mapAuthErrorMessage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('rate limit') || lower.contains('over_email_send_rate_limit')) {
      return 'Batas pengiriman email pendaftaran tercapai sementara. Coba lagi beberapa saat lagi, atau nonaktifkan Confirm email di pengaturan Auth Supabase.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Email atau kata sandi salah.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Email belum dikonfirmasi. Cek kotak masuk email Anda terlebih dahulu.';
    }
    if (lower.contains('already registered') || lower.contains('user_already_exists')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    return raw;
  }

  @override
  Future<AuthSessionModel?> restoreSession() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final row = await _client
          .from('profiles')
          .select('id, username, display_name, avatar_url, created_at, updated_at')
          .eq('id', user.id)
          .single();
      return AuthSessionModel(
        userId: user.id,
        email: user.email ?? '',
        profile: _profileFromMap(row),
        isRemoteAuthenticated: true,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AuthSessionModel> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
  }) async {
    final cleanUsername = username.normalizedUsername;
    try {
      final available = await isUsernameAvailable(cleanUsername);
      if (!available) {
        throw const ValidationException('Username sudah dipakai pengguna lain.');
      }
      final res = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'username': cleanUsername,
          'display_name': displayName.trim(),
        },
      );
      final user = res.user;
      if (user == null) {
        throw const UnauthorizedException('Gagal membuat akun.');
      }
      if (res.session == null) {
        throw const ValidationException(
          'Pendaftaran berhasil. Silakan cek email Anda untuk konfirmasi sebelum masuk.',
        );
      }
      final row = await _client
          .from('profiles')
          .select('id, username, display_name, avatar_url, created_at, updated_at')
          .eq('id', user.id)
          .maybeSingle();

      final profile = row != null
          ? _profileFromMap(row)
          : ProfileModel(
              id: user.id,
              username: cleanUsername,
              displayName: displayName.trim(),
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            );

      return AuthSessionModel(
        userId: user.id,
        email: user.email ?? email.trim(),
        profile: profile,
        isRemoteAuthenticated: true,
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<AuthSessionModel> signIn({
    required String email,
    required String password,
  }) async {
    try {
      var loginEmail = email.trim();
      if (!Validators.isEmail(loginEmail)) {
        final cleanUsername = loginEmail.normalizedUsername;
        final resolved = await _client.rpc(
          'resolve_login_email_by_username',
          params: {'p_username': cleanUsername},
        );
        if (resolved == null || resolved.toString().trim().isEmpty) {
          throw const UnauthorizedException(
            'Email/username atau kata sandi salah.',
          );
        }
        loginEmail = resolved.toString().trim();
      }

      final res = await _client.auth.signInWithPassword(
        email: loginEmail,
        password: password,
      );
      final user = res.user;
      if (user == null) {
        throw const UnauthorizedException(
          'Email/username atau kata sandi salah.',
        );
      }
      final row = await _client
          .from('profiles')
          .select('id, username, display_name, avatar_url, created_at, updated_at')
          .eq('id', user.id)
          .single();
      return AuthSessionModel(
        userId: user.id,
        email: user.email ?? loginEmail,
        profile: _profileFromMap(row),
        isRemoteAuthenticated: true,
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  @override
  Future<ProfileModel> updateProfile({
    required String userId,
    required String username,
    required String displayName,
    String? avatarUrl,
  }) async {
    try {
      final row = await _client
          .from('profiles')
          .update({
            'username': username.normalizedUsername,
            'display_name': displayName.trim(),
            'avatar_url': avatarUrl,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', userId)
          .select('id, username, display_name, avatar_url, created_at, updated_at')
          .single();
      return _profileFromMap(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  Future<void> _verifyCurrentPassword(String currentPassword) async {
    final user = _client.auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      throw const UnauthorizedException('Sesi login tidak valid.');
    }
    try {
      await _client.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
    } on AuthException {
      throw const UnauthorizedException('Kata sandi saat ini salah.');
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _verifyCurrentPassword(currentPassword);
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    try {
      await _verifyCurrentPassword(currentPassword);
      await _client.rpc('delete_my_account_atomic');
      try {
        await _client.auth.signOut();
      } catch (_) {}
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<bool> isUsernameAvailable(String username) async {
    try {
      final res = await _client.rpc(
        'is_username_available',
        params: {'p_username': username.normalizedUsername},
      );
      return res == true;
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<List<ProfileModel>> searchProfilesByUsername(String query) async {
    try {
      final rows = await _client.rpc(
        'search_profiles_by_username',
        params: {'p_query': query.normalizedUsername},
      ) as List<dynamic>;
      final now = DateTime.now();
      return rows.cast<Map<String, dynamic>>().map((r) {
        return ProfileModel(
          id: r['id'] as String,
          username: r['username'] as String,
          displayName: r['display_name'] as String,
          avatarUrl: r['avatar_url'] as String?,
          createdAt: now,
          updatedAt: now,
        );
      }).toList();
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<UserWorkspaceSnapshot> fetchWorkspaceSnapshot(String userId) async {
    try {
      final groupRows = await _client
          .from('groups')
          .select()
          .order('created_at', ascending: false);

      final groups =
          (groupRows as List<dynamic>).cast<Map<String, dynamic>>().map(_groupFromMap).toList();

      List<GroupInvitationModel> incomingInvitations;
      try {
        final rpcRows =
            await _client.rpc('get_my_incoming_invitations') as List<dynamic>;
        incomingInvitations = rpcRows
            .cast<Map<String, dynamic>>()
            .map(
              (r) => GroupInvitationModel(
                id: r['id'] as String,
                groupId: r['group_id'] as String,
                groupName: r['group_name'] as String?,
                invitedUserId: r['invited_user_id'] as String?,
                invitedBy: r['invited_by'] as String,
                invitedByUsername: r['invited_by_username'] as String?,
                invitedByDisplayName: r['invited_by_display_name'] as String?,
                method: InvitationMethod.fromValue(r['method'] as String),
                status: InvitationStatus.fromValue(r['status'] as String),
                expiresAt: r['expires_at'] != null
                    ? DateTime.parse(r['expires_at'] as String)
                    : null,
                createdAt: DateTime.parse(r['created_at'] as String),
                updatedAt: DateTime.parse(r['updated_at'] as String),
              ),
            )
            .toList();
      } catch (_) {
        final invRows = await _client
            .from('group_invitations')
            .select(
                '*, groups(name), inviter:profiles!invited_by(username, display_name)')
            .eq('invited_user_id', userId)
            .order('created_at', ascending: false);

        incomingInvitations = (invRows as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map(_invitationFromMap)
            .toList();
      }

      final bundles = <GroupBundlePayload>[];
      for (final g in groups) {
        bundles.add(await fetchGroupBundle(g.id));
      }

      return UserWorkspaceSnapshot(
        groups: groups,
        incomingInvitations: incomingInvitations,
        bundles: bundles,
        isAuthoritative: true,
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<GroupBundlePayload> fetchGroupBundle(String groupId) async {
    try {
      final gRow = await _client.from('groups').select().eq('id', groupId).single();
      final group = _groupFromMap(gRow);

      final mRows = await _client
          .from('group_members')
          .select('*, profiles(id, username, display_name, avatar_url, created_at, updated_at)')
          .eq('group_id', groupId);

      final members = (mRows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(_memberFromMap)
          .toList();

      final iRows = await _client
          .from('group_invitations')
          .select(
            '*, invited:profiles!invited_user_id(username, display_name), '
            'inviter:profiles!invited_by(username, display_name)',
          )
          .eq('group_id', groupId)
          .order('created_at', ascending: false);

      final invitations = (iRows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(_invitationFromMap)
          .toList();

      final eRows = await _client
          .from('expenses')
          .select('*, expense_shares(*)')
          .eq('group_id', groupId)
          .order('date', ascending: false);

      final expenses = (eRows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(_expenseWithSharesFromMap)
          .toList();

      final sRows = await _client
          .from('settlements')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: false);

      final settlements = (sRows as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(_settlementFromMap)
          .toList();

      return GroupBundlePayload(
        group: group,
        members: members,
        invitations: invitations,
        expenses: expenses,
        settlements: settlements,
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<GroupModel> createGroup({
    required String id,
    required String name,
    required String currency,
    required String inviteCode,
  }) async {
    try {
      final row = await _client.rpc(
        'create_group_with_admin',
        params: {
          'p_id': id,
          'p_name': name,
          'p_currency': currency,
          'p_invite_code': inviteCode,
        },
      ) as Map<String, dynamic>;
      return _groupFromMap(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<GroupModel> updateGroup({
    required String groupId,
    required String name,
    required String currency,
    required int expectedVersion,
  }) async {
    try {
      final rows = await _client
          .from('groups')
          .update({
            'name': name.trim(),
            'currency': currency.toUpperCase(),
            'version': expectedVersion + 1,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', groupId)
          .eq('version', expectedVersion)
          .select();
      final list = rows as List<dynamic>;
      if (list.isEmpty) {
        throw const SyncConflictException(
          'Pengaturan grup sudah diubah anggota lain.',
        );
      }
      return _groupFromMap(list.first as Map<String, dynamic>);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<GroupModel> regenerateInviteCode({
    required String groupId,
    required String inviteCode,
    required DateTime expiresAt,
  }) async {
    try {
      final row = await _client
          .from('groups')
          .update({
            'invite_code': inviteCode.trim().toUpperCase(),
            'invite_code_expires_at': expiresAt.toUtc().toIso8601String(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', groupId)
          .select()
          .single();
      return _groupFromMap(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<void> deleteGroup({required String groupId}) async {
    try {
      final rows = await _client
          .from('groups')
          .delete()
          .eq('id', groupId)
          .select('id');
      if ((rows as List<dynamic>).isEmpty) {
        throw const ForbiddenException(
          'Hanya admin grup yang dapat menghapus grup ini.',
        );
      }
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<GroupInvitationModel> inviteMemberByUsername({
    required String groupId,
    required String username,
  }) async {
    try {
      final row = await _client.rpc(
        'invite_member_by_username',
        params: {
          'p_group_id': groupId,
          'p_username': username.normalizedUsername,
        },
      ) as Map<String, dynamic>;
      return _invitationFromMap(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<GroupInvitationModel> requestJoinByCode(String inviteCode) async {
    try {
      final row = await _client.rpc(
        'request_join_by_code_atomic',
        params: {'p_invite_code': inviteCode.trim().toUpperCase()},
      ) as Map<String, dynamic>;
      return _invitationFromMap(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<GroupInvitationModel> respondToInvitation({
    required String invitationId,
    required bool accept,
  }) async {
    try {
      final row = await _client.rpc(
        'respond_to_invitation_atomic',
        params: {'p_invitation_id': invitationId, 'p_accept': accept},
      ) as Map<String, dynamic>;
      return _invitationFromMap(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<void> reviewMemberRequest({
    required String groupId,
    required String userId,
    required bool approve,
  }) async {
    try {
      await _client.rpc(
        'review_member_request_atomic',
        params: {
          'p_group_id': groupId,
          'p_user_id': userId,
          'p_approve': approve,
        },
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<String> removeOrArchiveMember({
    required String groupId,
    required String targetUserId,
    bool archive = false,
    String? replacementUserId,
  }) async {
    try {
      final res = await _client.rpc(
        'remove_or_archive_member_atomic',
        params: {
          'p_group_id': groupId,
          'p_target_user_id': targetUserId,
          'p_archive': archive,
          'p_replacement_user_id': replacementUserId,
        },
      );
      return res.toString();
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<ExpenseWithShares> createExpense({
    required ExpenseModel expense,
    required List<ExpenseShareModel> shares,
  }) async {
    try {
      final row = await _client.rpc(
        'create_expense_atomic',
        params: {
          'p_id': expense.id,
          'p_group_id': expense.groupId,
          'p_title': expense.title,
          'p_amount': expense.amount,
          'p_paid_by': expense.paidBy,
          'p_split_method': expense.splitMethod.value,
          'p_date': expense.date.toUtc().toIso8601String(),
          'p_note': expense.note,
          'p_shares': shares
              .map(
                (s) => {
                  'id': s.id,
                  'member_id': s.memberId,
                  'share_amount': s.shareAmount,
                },
              )
              .toList(),
        },
      ) as Map<String, dynamic>;
      return ExpenseWithShares(
        expense: _expenseFromMap(row),
        shares: shares,
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<ExpenseWithShares> updateExpense({
    required ExpenseModel expense,
    required List<ExpenseShareModel> shares,
    required int expectedVersion,
  }) async {
    try {
      final row = await _client.rpc(
        'update_expense_atomic',
        params: {
          'p_expense_id': expense.id,
          'p_expected_version': expectedVersion,
          'p_title': expense.title,
          'p_amount': expense.amount,
          'p_paid_by': expense.paidBy,
          'p_split_method': expense.splitMethod.value,
          'p_date': expense.date.toUtc().toIso8601String(),
          'p_note': expense.note,
          'p_shares': shares
              .map(
                (s) => {
                  'id': s.id,
                  'member_id': s.memberId,
                  'share_amount': s.shareAmount,
                },
              )
              .toList(),
        },
      ) as Map<String, dynamic>;
      return ExpenseWithShares(
        expense: _expenseFromMap(row),
        shares: shares,
      );
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<ExpenseModel> deleteExpense({
    required String expenseId,
    required int expectedVersion,
  }) async {
    try {
      final row = await _client.rpc(
        'soft_delete_expense_atomic',
        params: {
          'p_expense_id': expenseId,
          'p_expected_version': expectedVersion,
        },
      ) as Map<String, dynamic>;
      return _expenseFromMap(row);
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  Future<SettlementModel> upsertSettlement({
    required SettlementModel settlement,
    required int expectedVersion,
    required bool isNew,
  }) async {
    try {
      if (isNew) {
        final row = await _client
            .from('settlements')
            .insert({
              'id': settlement.id,
              'group_id': settlement.groupId,
              'from_member': settlement.fromMember,
              'to_member': settlement.toMember,
              'amount': settlement.amount,
              'paid_amount': settlement.paidAmount,
              'status': settlement.status.value,
              'note': settlement.note,
              'created_by': settlement.createdBy,
              'paid_at': settlement.paidAt?.toUtc().toIso8601String(),
              'version': 1,
            })
            .select()
            .single();
        return _settlementFromMap(row);
      } else {
        final rows = await _client
            .from('settlements')
            .update({
              'paid_amount': settlement.paidAmount,
              'status': settlement.status.value,
              'note': settlement.note,
              'paid_at': settlement.paidAt?.toUtc().toIso8601String(),
              'version': expectedVersion + 1,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', settlement.id)
            .eq('version', expectedVersion)
            .select();
        final list = rows as List<dynamic>;
        if (list.isEmpty) {
          throw const SyncConflictException(
            'Data pelunasan sudah diperbarui anggota lain.',
          );
        }
        return _settlementFromMap(list.first as Map<String, dynamic>);
      }
    } catch (e) {
      _rethrowMapped(e);
    }
  }

  @override
  void Function() subscribeToGroup(
    String groupId,
    void Function() onRemoteChange,
  ) {
    final channel = _client.channel('talangin:group:$groupId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'expenses',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (_) => onRemoteChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'settlements',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (_) => onRemoteChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (_) => onRemoteChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_invitations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (_) => onRemoteChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'groups',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: groupId,
          ),
          callback: (_) => onRemoteChange(),
        )
        .subscribe();

    return () {
      _client.removeChannel(channel);
    };
  }

  @override
  void Function() subscribeToUserInvitations(
    String userId,
    void Function() onRemoteChange,
  ) {
    final channel = _client.channel('talangin:user:$userId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_invitations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'invited_user_id',
            value: userId,
          ),
          callback: (_) => onRemoteChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => onRemoteChange(),
        )
        .subscribe();

    return () {
      _client.removeChannel(channel);
    };
  }

  ProfileModel _profileFromMap(Map<String, dynamic> m) {
    return ProfileModel(
      id: m['id'] as String,
      username: m['username'] as String,
      displayName: m['display_name'] as String,
      avatarUrl: m['avatar_url'] as String?,
      createdAt: DateTime.parse(m['created_at'] as String),
      updatedAt: DateTime.parse(m['updated_at'] as String),
    );
  }

  GroupModel _groupFromMap(Map<String, dynamic> m) {
    return GroupModel(
      id: m['id'] as String,
      name: m['name'] as String,
      currency: m['currency'] as String? ?? 'IDR',
      inviteCode: m['invite_code'] as String,
      inviteCodeExpiresAt: m['invite_code_expires_at'] != null
          ? DateTime.parse(m['invite_code_expires_at'] as String)
          : null,
      createdBy: m['created_by'] as String,
      version: (m['version'] as num?)?.toInt() ?? 1,
      createdAt: DateTime.parse(m['created_at'] as String),
      updatedAt: DateTime.parse(m['updated_at'] as String),
    );
  }

  GroupMemberModel _memberFromMap(Map<String, dynamic> m) {
    final p = _profileFromMap(m['profiles'] as Map<String, dynamic>);
    return GroupMemberModel(
      groupId: m['group_id'] as String,
      userId: m['user_id'] as String,
      role: MemberRole.fromValue(m['role'] as String),
      status: MembershipStatus.fromValue(m['status'] as String),
      joinedAt: m['joined_at'] != null
          ? DateTime.parse(m['joined_at'] as String)
          : null,
      updatedAt: DateTime.parse(m['updated_at'] as String),
      profile: p,
    );
  }

  GroupInvitationModel _invitationFromMap(Map<String, dynamic> m) {
    final groupMap = m['groups'] as Map<String, dynamic>?;
    final invitedMap = m['invited'] as Map<String, dynamic>?;
    final inviterMap = m['inviter'] as Map<String, dynamic>?;
    return GroupInvitationModel(
      id: m['id'] as String,
      groupId: m['group_id'] as String,
      groupName: groupMap?['name'] as String?,
      invitedUserId: m['invited_user_id'] as String?,
      invitedUsername: invitedMap?['username'] as String?,
      invitedDisplayName: invitedMap?['display_name'] as String?,
      invitedBy: m['invited_by'] as String,
      invitedByUsername: inviterMap?['username'] as String?,
      invitedByDisplayName: inviterMap?['display_name'] as String?,
      method: InvitationMethod.fromValue(m['method'] as String),
      status: InvitationStatus.fromValue(m['status'] as String),
      expiresAt: m['expires_at'] != null
          ? DateTime.parse(m['expires_at'] as String)
          : null,
      createdAt: DateTime.parse(m['created_at'] as String),
      updatedAt: DateTime.parse(m['updated_at'] as String),
    );
  }

  ExpenseModel _expenseFromMap(Map<String, dynamic> m) {
    return ExpenseModel(
      id: m['id'] as String,
      groupId: m['group_id'] as String,
      title: m['title'] as String,
      amount: (m['amount'] as num).toInt(),
      paidBy: m['paid_by'] as String,
      createdBy: m['created_by'] as String,
      splitMethod: SplitMethod.fromValue(m['split_method'] as String),
      date: DateTime.parse(m['date'] as String),
      note: m['note'] as String?,
      version: (m['version'] as num?)?.toInt() ?? 1,
      isDeleted: m['is_deleted'] as bool? ?? false,
      syncStatus: SyncStatus.synced,
      createdAt: DateTime.parse(m['created_at'] as String),
      updatedAt: DateTime.parse(m['updated_at'] as String),
    );
  }

  ExpenseWithShares _expenseWithSharesFromMap(Map<String, dynamic> m) {
    final rawShares = (m['expense_shares'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    return ExpenseWithShares(
      expense: _expenseFromMap(m),
      shares: rawShares
          .map(
            (s) => ExpenseShareModel(
              id: s['id'] as String,
              expenseId: s['expense_id'] as String,
              memberId: s['member_id'] as String,
              shareAmount: (s['share_amount'] as num).toInt(),
            ),
          )
          .toList(),
    );
  }

  SettlementModel _settlementFromMap(Map<String, dynamic> m) {
    return SettlementModel(
      id: m['id'] as String,
      groupId: m['group_id'] as String,
      fromMember: m['from_member'] as String,
      toMember: m['to_member'] as String,
      amount: (m['amount'] as num).toInt(),
      paidAmount: (m['paid_amount'] as num).toInt(),
      status: SettlementStatus.fromValue(m['status'] as String),
      note: m['note'] as String?,
      createdBy: m['created_by'] as String,
      paidAt: m['paid_at'] != null
          ? DateTime.parse(m['paid_at'] as String)
          : null,
      version: (m['version'] as num?)?.toInt() ?? 1,
      syncStatus: SyncStatus.synced,
      createdAt: DateTime.parse(m['created_at'] as String),
      updatedAt: DateTime.parse(m['updated_at'] as String),
    );
  }
}

