import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/bottom_nav_shell.dart';
import '../features/auth/viewmodels/auth_viewmodel.dart';
import '../features/auth/views/auth_screen.dart';
import '../features/auth/views/onboarding_screen.dart';
import '../features/balances/views/balances_screen.dart';
import '../features/expenses/views/add_edit_expense_screen.dart';
import '../features/expenses/views/expense_detail_screen.dart';
import '../features/expenses/views/transactions_screen.dart';
import '../features/groups/views/home_screen.dart';
import '../features/members/views/members_screen.dart';
import '../features/profiles/viewmodels/app_preferences_viewmodel.dart';
import '../features/profiles/views/settings_screen.dart';
import '../features/settlements/views/settlements_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this.ref) {
    ref.listen(authSessionProvider, (_, _) => notifyListeners());
    ref.listen(appPreferencesProvider, (_, _) => notifyListeners());
  }
  final Ref ref;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/home',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authAsync = ref.read(authSessionProvider);
      if (authAsync.isLoading) return null;

      final session = authAsync.value;
      final seenOnboarding = ref.read(appPreferencesProvider).hasSeenOnboarding;
      final loc = state.matchedLocation;

      if (session == null) {
        if (!seenOnboarding) {
          return loc == '/onboarding' ? null : '/onboarding';
        }
        return loc == '/auth' ? null : '/auth';
      }

      if (loc == '/onboarding' || loc == '/auth') {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return BottomNavShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) => const TransactionsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/members',
                builder: (context, state) => const MembersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/expense/new',
        builder: (context, state) => const AddEditExpenseScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/expense/:id',
        builder: (context, state) => ExpenseDetailScreen(
          expenseId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/expense/:id/edit',
        builder: (context, state) => AddEditExpenseScreen(
          expenseId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/balances',
        builder: (context, state) => BalancesScreen(
          focusMemberId: state.uri.queryParameters['memberId'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/settlements',
        builder: (context, state) => const SettlementsScreen(),
      ),
    ],
  );
});

