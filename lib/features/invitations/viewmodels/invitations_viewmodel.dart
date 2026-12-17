import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../models/invitation_models.dart';
import '../repositories/invitation_repository.dart';

final incomingInvitationsProvider =
    StreamProvider<List<GroupInvitationModel>>((ref) {
  final session = ref.watch(authSessionProvider).value;
  if (session == null) return Stream.value(const []);
  return ref
      .watch(invitationRepositoryProvider)
      .watchIncomingInvitations(session.userId);
});

final activeGroupInvitationsProvider =
    StreamProvider<List<GroupInvitationModel>>((ref) {
  final group = ref.watch(activeGroupProvider);
  if (group == null) return Stream.value(const []);
  return ref
      .watch(invitationRepositoryProvider)
      .watchGroupInvitations(group.id);
});

class InvitationActionViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<GroupInvitationModel> inviteByUsername({
    required String groupId,
    required String username,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    return ref.read(invitationRepositoryProvider).inviteByUsername(
          groupId: groupId,
          actorUserId: session.userId,
          username: username,
        );
  }

  Future<GroupInvitationModel> requestJoinByCode(String inviteCode) async {
    final session = ref.read(authSessionProvider).value!;
    return ref.read(invitationRepositoryProvider).requestJoinByCode(
          userId: session.userId,
          inviteCode: inviteCode,
        );
  }

  Future<void> respondToInvitation({
    required String invitationId,
    required bool accept,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    await ref.read(invitationRepositoryProvider).respondToInvitation(
          invitationId: invitationId,
          actorUserId: session.userId,
          accept: accept,
        );
  }

  Future<void> reviewMemberRequest({
    required String groupId,
    required String targetUserId,
    required bool approve,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    await ref.read(invitationRepositoryProvider).reviewMemberRequest(
          groupId: groupId,
          actorUserId: session.userId,
          targetUserId: targetUserId,
          approve: approve,
        );
  }
}

final invitationActionViewModelProvider =
    NotifierProvider<InvitationActionViewModel, AsyncValue<void>>(
  InvitationActionViewModel.new,
);

