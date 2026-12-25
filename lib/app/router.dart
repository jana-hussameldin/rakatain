import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/routes.dart';
import 'package:rakatain/features/home/shell.dart';

/// Set once the first frame's router exists, so events can reach it.
final startLocationProvider = StateProvider<String?>((ref) => null);
final pendingLocationProvider = StateProvider<String?>((ref) => null);

final routerProvider = Provider.family<GoRouter, String>((ref, start) {
  final pending = ref.read(pendingLocationProvider);
  return GoRouter(
    initialLocation: pending ?? start,
    // An unknown or stale link (old notification, typed URL) lands on home
    // instead of the framework's debug error page.
    onException: (context, state, router) => router.go('/home'),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          for (final tab in tabRoutes)
            StatefulShellBranch(
              routes: [GoRoute(path: tab.path, builder: (context, state) => tab.builder(state))],
            ),
        ],
      ),
      for (final r in appRoutes) GoRoute(path: r.path, builder: (context, state) => r.builder(state)),
    ],
  );
});
