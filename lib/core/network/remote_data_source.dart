import '../../features/auth/models/auth_models.dart';
import '../../features/expenses/models/expense_models.dart';
import '../../features/groups/models/group_models.dart';
import '../../features/invitations/models/invitation_models.dart';
import '../../features/members/models/member_models.dart';
import '../../features/profiles/models/profile_model.dart';
import '../../features/settlements/models/settlement_models.dart';

class GroupBundlePayload {
  const GroupBundlePayload({
    required this.group,
    required this.members,
    required this.invitations,
    required this.expenses,
    required this.settlements,
  });

  final GroupModel group;
  final List<GroupMemberModel> members;
  final List<GroupInvitationModel> invitations;
  final List<ExpenseWithShares> expenses;
  final List<SettlementModel> settlements;
}

class UserWorkspaceSnapshot {
  const UserWorkspaceSnapshot({
    required this.groups,
    required this.incomingInvitations,
    required this.bundles,
    this.isAuthoritative = false,
  });

  final List<GroupModel> groups;
  final List<GroupInvitationModel> incomingInvitations;
  final List<GroupBundlePayload> bundles;
  final bool isAuthoritative;
}

abstract interface class RemoteDataSource {
  bool get isRemoteEnabled;

  Future<AuthSessionModel?> restoreSession();

  Future<AuthSessionModel> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
  });

  Future<AuthSessionModel> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut();

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  Future<void> deleteAccount({required String currentPassword});

  Future<ProfileModel> updateProfile({
    required String userId,
    required String username,
    required String displayName,
    String? avatarUrl,
  });

  Future<bool> isUsernameAvailable(String username);

  Future<List<ProfileModel>> searchProfilesByUsername(String query);

  Future<UserWorkspaceSnapshot> fetchWorkspaceSnapshot(String userId);

  Future<GroupBundlePayload> fetchGroupBundle(String groupId);

  Future<GroupModel> createGroup({
    required String id,
    required String name,
    required String currency,
    required String inviteCode,
  });

  Future<GroupModel> updateGroup({
    required String groupId,
    required String name,
    required String currency,
    required int expectedVersion,
  });

  Future<GroupModel> regenerateInviteCode({
    required String groupId,
    required String inviteCode,
    required DateTime expiresAt,
  });

  Future<void> deleteGroup({required String groupId});

  Future<GroupInvitationModel> inviteMemberByUsername({
    required String groupId,
    required String username,
  });

  Future<GroupInvitationModel> requestJoinByCode(String inviteCode);

  Future<GroupInvitationModel> respondToInvitation({
    required String invitationId,
    required bool accept,
  });

  Future<void> reviewMemberRequest({
    required String groupId,
    required String userId,
    required bool approve,
  });

  Future<String> removeOrArchiveMember({
    required String groupId,
    required String targetUserId,
    bool archive = false,
    String? replacementUserId,
  });

  Future<ExpenseWithShares> createExpense({
    required ExpenseModel expense,
    required List<ExpenseShareModel> shares,
  });

  Future<ExpenseWithShares> updateExpense({
    required ExpenseModel expense,
    required List<ExpenseShareModel> shares,
    required int expectedVersion,
  });

  Future<ExpenseModel> deleteExpense({
    required String expenseId,
    required int expectedVersion,
  });

  Future<SettlementModel> upsertSettlement({
    required SettlementModel settlement,
    required int expectedVersion,
    required bool isNew,
  });

  void Function() subscribeToGroup(
    String groupId,
    void Function() onRemoteChange,
  );

  void Function() subscribeToUserInvitations(
    String userId,
    void Function() onRemoteChange,
  );
}

