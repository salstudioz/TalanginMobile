import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../profiles/models/profile_model.dart';
import '../../profiles/repositories/profile_repository.dart';
import '../../profiles/viewmodels/app_preferences_viewmodel.dart';
import '../models/auth_models.dart';
import '../repositories/auth_repository.dart';

class AuthViewModel extends AsyncNotifier<AuthSessionModel?> {
  @override
  Future<AuthSessionModel?> build() {
    return ref.watch(authRepositoryProvider).restoreSession();
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).signIn(
            email: email,
            password: password,
          ),
    );
    if (state.hasError) {
      throw state.error!;
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String username,
    required String displayName,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).signUp(
            email: email,
            password: password,
            username: username,
            displayName: displayName,
          ),
    );
    if (state.hasError) {
      throw state.error!;
    }
  }

  Future<void> signInWithDemoWorkspace() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).seedAndSignInDemo(),
    );
    if (state.hasError) {
      throw state.error!;
    }
  }

  Future<void> switchLocalAccount(String userId) async {
    await ref.read(appPreferencesProvider.notifier).setActiveGroupId(null);
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).switchLocalAccount(userId),
    );
    if (state.hasError) {
      throw state.error!;
    }
  }

  Future<void> updateProfile({
    required String username,
    required String displayName,
  }) async {
    final current = state.value;
    if (current == null) return;
    final updated = await ref.read(profileRepositoryProvider).updateProfile(
          userId: current.userId,
          username: username,
          displayName: displayName,
          avatarUrl: current.profile.avatarUrl,
        );
    state = AsyncData(current.copyWith(profile: updated));
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final current = state.value;
    if (current == null) {
      throw const UnauthorizedException('Sesi login tidak ditemukan.');
    }
    await ref.read(authRepositoryProvider).changePassword(
          userId: current.userId,
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
  }

  Future<void> deleteAccount({required String currentPassword}) async {
    final current = state.value;
    if (current == null) {
      throw const UnauthorizedException('Sesi login tidak ditemukan.');
    }
    final repo = ref.read(authRepositoryProvider);
    final prefs = ref.read(appPreferencesProvider.notifier);
    await repo.deleteAccount(
      userId: current.userId,
      currentPassword: currentPassword,
    );
    await prefs.setActiveGroupId(null);
    if (ref.mounted) {
      state = const AsyncData(null);
    }
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    await ref.read(appPreferencesProvider.notifier).setActiveGroupId(null);
    state = const AsyncData(null);
  }
}

final authSessionProvider =
    AsyncNotifierProvider<AuthViewModel, AuthSessionModel?>(
  AuthViewModel.new,
);

final localProfilesProvider = FutureProvider<List<ProfileModel>>((ref) async {
  ref.watch(authSessionProvider);
  return ref.read(authRepositoryProvider).listLocalProfiles();
});

