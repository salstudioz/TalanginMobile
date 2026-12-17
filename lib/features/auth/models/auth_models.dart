import 'package:flutter/foundation.dart';
import '../../../features/profiles/models/profile_model.dart';

@immutable
class AuthSessionModel {
  const AuthSessionModel({
    required this.userId,
    required this.email,
    required this.profile,
    this.isRemoteAuthenticated = false,
  });

  final String userId;
  final String email;
  final ProfileModel profile;
  final bool isRemoteAuthenticated;

  AuthSessionModel copyWith({
    String? email,
    ProfileModel? profile,
    bool? isRemoteAuthenticated,
  }) {
    return AuthSessionModel(
      userId: userId,
      email: email ?? this.email,
      profile: profile ?? this.profile,
      isRemoteAuthenticated:
          isRemoteAuthenticated ?? this.isRemoteAuthenticated,
    );
  }
}

