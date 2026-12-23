import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/browse/screens/browse_shell.dart';
import '../../features/library/screens/details_screen.dart';
import '../../features/player/play_queue.dart';
import '../../features/player/screens/player_screen.dart';
import '../xtream/xtream_models.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  // Re-runs the redirect on sign-in and sign-out.
  final status = ValueNotifier(AuthStatus.unknown);
  ref.listen(
    authProvider.select((s) => s.status),
    (_, next) => status.value = next,
    fireImmediately: true,
  );

  final router = GoRouter(
    initialLocation: '/browse',
    refreshListenable: status,
    redirect: (context, state) {
      final atLogin = state.matchedLocation == '/login';
      return switch (status.value) {
        AuthStatus.unknown => null,
        AuthStatus.unauthenticated => atLogin ? null : '/login',
        AuthStatus.authenticated => atLogin ? '/browse' : null,
      };
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/browse', builder: (_, _) => const BrowseShell()),
      // `extra` is lost if Android restores the app at one of these.
      GoRoute(
        path: '/details',
        redirect: (_, state) => state.extra is MediaItem ? null : '/browse',
        builder: (_, state) => DetailsScreen(item: state.extra! as MediaItem),
      ),
      GoRoute(
        path: '/player',
        redirect: (_, state) => state.extra is PlayQueue ? null : '/browse',
        builder: (_, state) => PlayerScreen(queue: state.extra! as PlayQueue),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    status.dispose();
  });
  return router;
});
