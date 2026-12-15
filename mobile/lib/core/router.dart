import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/email_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/goals/goal_detail_screen.dart';
import '../features/home/home_screen.dart';
import '../features/profile/delete_account_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/goals/goal_form_screen.dart';
import '../features/family_plan/family_plan_screen.dart';
import '../features/co_save/co_save_screen.dart';
import '../features/co_save/join_vault_screen.dart';
import '../features/co_save/vault_form_screen.dart';
import '../features/family_plan/plan_form_screen.dart';
import '../features/goals/goals_screen.dart';
import '../features/radar/radar_screen.dart';
import '../features/radar/subscription_form_screen.dart';
import '../features/shell/shell_screen.dart';
import '../features/shell/tab_placeholder.dart';
import 'auth/auth_providers.dart';
import 'auth/auth_repository.dart';

const _home = '/home';

/// Tujuan balik aman: hanya path internal, bukan `//host`, bukan layar login/splash.
String? safeFrom(String? from) {
  if (from == null || !from.startsWith('/') || from.startsWith('//')) {
    return null;
  }
  if (from.startsWith('/login') || from.startsWith('/splash')) return null;
  return from;
}

/// Guard auth (AUTH-001/002, docs/mobile-plan.md §2.4). Fungsi murni supaya mudah diuji.
/// 1. Status belum diketahui -> `/splash` (lokasi asal dibawa lewat `from`).
/// 2. Tanpa sesi dan bukan `/login*` -> `/login?from=<asal>`.
/// 3. Ada sesi dan di `/login*`, `/splash`, atau `/` -> `from` bila aman, selain itu `/home`.
String? authRedirect(AsyncValue<AuthUser?> auth, Uri uri) {
  final path = uri.path;
  final isLogin = path.startsWith('/login');
  final isSplash = path == '/splash';

  if (auth.isLoading && !auth.hasValue) {
    if (isSplash) return null;
    final from = safeFrom(uri.toString());
    return from == null
        ? '/splash'
        : '/splash?from=${Uri.encodeComponent(from)}';
  }

  final signedIn = auth.value != null;
  if (!signedIn) {
    if (isLogin) return null;
    final from = isSplash
        ? safeFrom(uri.queryParameters['from'])
        : safeFrom(uri.toString());
    return from == null ? '/login' : '/login?from=${Uri.encodeComponent(from)}';
  }

  if (isLogin || isSplash) {
    return safeFrom(uri.queryParameters['from']) ?? _home;
  }
  if (path == '/') return _home;
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) =>
        authRedirect(ref.read(authStateProvider), state.uri),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: '/login',
        builder: (_, state) =>
            LoginScreen(from: state.uri.queryParameters['from']),
        routes: [
          GoRoute(
            path: 'email',
            builder: (_, state) =>
                EmailScreen(from: state.uri.queryParameters['from']),
          ),
        ],
      ),
      GoRoute(path: '/goals/new', builder: (_, _) => const GoalFormScreen()),
      GoRoute(
        path: '/goals/:goalId',
        builder: (_, state) =>
            GoalDetailScreen(goalId: state.pathParameters['goalId']!),
      ),
      GoRoute(
        path: '/goals/:goalId/edit',
        builder: (_, state) =>
            GoalFormScreen(goalId: state.pathParameters['goalId']),
      ),
      GoRoute(
        path: '/radar/new',
        builder: (_, _) => const SubscriptionFormScreen(),
      ),
      GoRoute(
        path: '/radar/:subscriptionId/edit',
        builder: (_, state) => SubscriptionFormScreen(
          subscriptionId: state.pathParameters['subscriptionId'],
        ),
      ),
      GoRoute(
        path: '/family-plan/new',
        builder: (_, _) => const PlanFormScreen(),
      ),
      GoRoute(
        path: '/family-plan/:planId/edit',
        builder: (_, state) =>
            PlanFormScreen(planId: state.pathParameters['planId']),
      ),
      GoRoute(
        path: '/family-plan',
        builder: (_, _) => const FamilyPlanScreen(),
      ),
      GoRoute(path: '/settings', builder: (_, _) => const ProfileScreen()),
      GoRoute(
        path: '/settings/delete-account',
        builder: (_, _) => const DeleteAccountScreen(),
      ),
      GoRoute(path: '/co-save/new', builder: (_, _) => const VaultFormScreen()),
      GoRoute(
        path: '/co-save/join',
        builder: (_, state) =>
            JoinVaultScreen(initialCode: state.uri.queryParameters['code']),
      ),
      // App link VLT-004: https://stashly.id/j/{code} membuka layar gabung dengan kode terisi.
      GoRoute(
        path: '/j/:code',
        redirect: (_, state) =>
            '/co-save/join?code=${Uri.encodeQueryComponent(state.pathParameters['code'] ?? '')}',
      ),
      GoRoute(
        path: '/co-save/:vaultId',
        builder: (_, state) =>
            VaultDetailScreen(vaultId: state.pathParameters['vaultId']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => ShellScreen(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: _home, builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/goals', builder: (_, _) => const GoalsScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/radar', builder: (_, _) => const RadarScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/co-save',
                builder: (_, _) => const CoSaveScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
