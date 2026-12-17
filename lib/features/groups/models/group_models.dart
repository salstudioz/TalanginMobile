import 'package:flutter/foundation.dart';

@immutable
class GroupModel {
  const GroupModel({
    required this.id,
    required this.name,
    required this.currency,
    required this.inviteCode,
    this.inviteCodeExpiresAt,
    required this.createdBy,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String currency;
  final String inviteCode;
  final DateTime? inviteCodeExpiresAt;
  final String createdBy;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isInviteCodeExpired =>
      inviteCodeExpiresAt != null &&
      inviteCodeExpiresAt!.isBefore(DateTime.now());

  GroupModel copyWith({
    String? name,
    String? currency,
    String? inviteCode,
    DateTime? inviteCodeExpiresAt,
    int? version,
    DateTime? updatedAt,
  }) {
    return GroupModel(
      id: id,
      name: name ?? this.name,
      currency: currency ?? this.currency,
      inviteCode: inviteCode ?? this.inviteCode,
      inviteCodeExpiresAt: inviteCodeExpiresAt ?? this.inviteCodeExpiresAt,
      createdBy: createdBy,
      version: version ?? this.version,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

