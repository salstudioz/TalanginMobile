import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/connectivity_service.dart';
import '../core/network/sync_engine.dart';
import '../features/auth/viewmodels/auth_viewmodel.dart';
import '../features/groups/viewmodels/groups_viewmodel.dart';
import '../features/profiles/viewmodels/app_preferences_viewmodel.dart';
import '../theme/app_theme.dart';
import 'router.dart';

class TalanginApp extends ConsumerStatefulWidget {
  const TalanginApp({super.key});

  @override
  ConsumerState<TalanginApp> createState() => _TalanginAppState();
}

class _TalanginAppState extends ConsumerState<TalanginApp> {
  void Function()? _unsubscribeRealtime;
  void Function()? _unsubscribeUserRealtime;
  String? _subscribedGroupId;
  String? _subscribedUserId;

  @override
  void dispose() {
    _unsubscribeRealtime?.call();
    _unsubscribeUserRealtime?.call();
    super.dispose();
  }

  void _syncRealtimeSubscription(String? groupId) {
    if (_subscribedGroupId == groupId) return;
    _unsubscribeRealtime?.call();
    _unsubscribeRealtime = null;
    _subscribedGroupId = groupId;

    final remote = ref.read(remoteDataSourceProvider);
    if (remote == null || !remote.isRemoteEnabled || groupId == null) return;

    _unsubscribeRealtime = remote.subscribeToGroup(groupId, () {
      ref.read(syncEngineProvider).pullGroupBundle(groupId);
    });
  }

  void _syncUserRealtimeSubscription(String? userId) {
    if (_subscribedUserId == userId) return;
    _unsubscribeUserRealtime?.call();
    _unsubscribeUserRealtime = null;
    _subscribedUserId = userId;

    final remote = ref.read(remoteDataSourceProvider);
    if (remote == null || !remote.isRemoteEnabled || userId == null) return;

    _unsubscribeUserRealtime = remote.subscribeToUserInvitations(userId, () {
      ref.read(syncEngineProvider).pullWorkspaceSnapshot(userId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(appPreferencesProvider).themeMode;
    final activeGroup = ref.watch(activeGroupProvider);
    final userId = ref.watch(authSessionProvider).value?.userId;

    _syncRealtimeSubscription(activeGroup?.id);
    _syncUserRealtimeSubscription(userId);

    ref.listen<ConnectivityState>(connectivityProvider, (prev, next) {
      if (prev != null && !prev.isOnline && next.isOnline) {
        final userId = ref.read(authSessionProvider).value?.userId;
        ref.read(syncEngineProvider).flushOutbox(
              isOnline: true,
              activeUserId: userId,
            );
      }
    });

    return MaterialApp.router(
      title: 'talangin.',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}

