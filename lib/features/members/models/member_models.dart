import 'package:flutter/foundation.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../profiles/models/profile_model.dart';

@immutable
class GroupMemberModel {
  const GroupMemberModel({
    required this.groupId,
    required this.userId,
    required this.role,
    required this.status,
    this.joinedAt,
    required this.updatedAt,
    required this.profile,
  });

  final String groupId;
  final String userId;
  final MemberRole role;
  final MembershipStatus status;
  final DateTime? joinedAt;
  final DateTime updatedAt;
  final ProfileModel profile;

  String get displayName => profile.displayName;
  String get username => profile.username;
  bool get isAdmin => role == MemberRole.admin && status == MembershipStatus.accepted;
  bool get isAccepted => status == MembershipStatus.accepted;
  bool get canAppearInLedger =>
      status == MembershipStatus.accepted || status == MembershipStatus.archived;

  GroupMemberModel copyWith({
    MemberRole? role,
    MembershipStatus? status,
    DateTime? joinedAt,
    DateTime? updatedAt,
    ProfileModel? profile,
  }) {
    return GroupMemberModel(
      groupId: groupId,
      userId: userId,
      role: role ?? this.role,
      status: status ?? this.status,
      joinedAt: joinedAt ?? this.joinedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      profile: profile ?? this.profile,
    );
  }
}

