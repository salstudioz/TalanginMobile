import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_edition.dart';

class AppPreferencesState {
  const AppPreferencesState({
    required this.hasSeenOnboarding,
    required this.hasSeenTutorial,
    required this.themeMode,
    required this.defaultCurrency,
    this.activeGroupId,
  });

  final bool hasSeenOnboarding;
  final bool hasSeenTutorial;
  final ThemeMode themeMode;
  final String defaultCurrency;
  final String? activeGroupId;

  AppPreferencesState copyWith({
    bool? hasSeenOnboarding,
    bool? hasSeenTutorial,
    ThemeMode? themeMode,
    String? defaultCurrency,
    String? Function()? activeGroupId,
  }) {
    return AppPreferencesState(
      hasSeenOnboarding: hasSeenOnboarding ?? this.hasSeenOnboarding,
      hasSeenTutorial: hasSeenTutorial ?? this.hasSeenTutorial,
      themeMode: themeMode ?? this.themeMode,
      defaultCurrency: defaultCurrency ?? this.defaultCurrency,
      activeGroupId:
          activeGroupId != null ? activeGroupId() : this.activeGroupId,
    );
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden at startup');
});

class AppPreferencesNotifier extends Notifier<AppPreferencesState> {
  static const _kOnboarding = 'talangin_onboarding_seen';
  static const _kTutorial = 'talangin_tutorial_seen';
  static const _kTheme = 'talangin_theme_mode';
  static const _kActiveGroup = 'talangin_active_group_id';
  static const _kCurrency = 'talangin_default_currency';

  @override
  AppPreferencesState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final rawTheme = prefs.getString(_kTheme);
    final themeMode = rawTheme == 'dark' ? ThemeMode.dark : ThemeMode.light;
    return AppPreferencesState(
      hasSeenOnboarding: prefs.getBool(_kOnboarding) ?? false,
      hasSeenTutorial: prefs.getBool(_kTutorial) ?? false,
      themeMode: themeMode,
      defaultCurrency: prefs.getString(_kCurrency) ?? 'IDR',
      activeGroupId: prefs.getString(_kActiveGroup),
    );
  }

  Future<void> markOnboardingSeen() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_kOnboarding, true);
    state = state.copyWith(hasSeenOnboarding: true);
  }

  Future<void> markTutorialSeen() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_kTutorial, true);
    state = state.copyWith(hasSeenTutorial: true);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_kTheme, mode == ThemeMode.dark ? 'dark' : 'light');
    state = state.copyWith(themeMode: mode);
  }

  Future<void> setActiveGroupId(String? groupId) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (groupId == null) {
      await prefs.remove(_kActiveGroup);
    } else {
      await prefs.setString(_kActiveGroup, groupId);
    }
    state = state.copyWith(activeGroupId: () => groupId);
  }

  Future<void> setDefaultCurrency(String currency) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final clean = currency.trim().toUpperCase();
    await prefs.setString(_kCurrency, clean);
    state = state.copyWith(defaultCurrency: clean);
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferencesState>(
  AppPreferencesNotifier.new,
);

class TutorialOverlayNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void maybeStartOnFirstInstall() {
    if (!AppEdition.isV2) return;
    final seen = ref.read(appPreferencesProvider).hasSeenTutorial;
    if (!seen && !state) {
      ref.read(appPreferencesProvider.notifier).markTutorialSeen();
      state = true;
    }
  }

  void replay() {
    if (!AppEdition.isV2) return;
    state = true;
  }

  void dismiss() {
    if (AppEdition.isV2 && !ref.read(appPreferencesProvider).hasSeenTutorial) {
      ref.read(appPreferencesProvider.notifier).markTutorialSeen();
    }
    state = false;
  }
}

final tutorialOverlayProvider =
    NotifierProvider<TutorialOverlayNotifier, bool>(
  TutorialOverlayNotifier.new,
);

