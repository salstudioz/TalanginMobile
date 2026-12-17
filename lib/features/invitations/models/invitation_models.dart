import 'package:flutter/foundation.dart';
import '../../../shared/enums/talangin_enums.dart';

@immutable
class GroupInvitationModel {
  const GroupInvitationModel({
    required this.id,
    required this.groupId,
    this.groupName,
    this.invitedUserId,
    this.invitedUsername,
    this.invitedDisplayName,
    required this.invitedBy,
    this.invitedByUsername,
    this.invitedByDisplayName,
    required this.method,
    required this.status,
    this.expiresAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String groupId;
  final String? groupName;
  final String? invitedUserId;
  final String? invitedUsername;
  final String? invitedDisplayName;
  final String invitedBy;
  final String? invitedByUsername;
  final String? invitedByDisplayName;
  final InvitationMethod method;
  final InvitationStatus status;
  final DateTime? expiresAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isExpired =>
      status == InvitationStatus.expired ||
      (expiresAt != null && expiresAt!.isBefore(DateTime.now()));
}

