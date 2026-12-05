import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../features/authentication/login_page.dart';
import '../../features/dashboard/app_shell.dart';

class AppRouter {
  static GoRouter create({
    required bool Function() isAuthenticated,
    required Listenable refreshListenable,
  }) => GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshListenable,
    debugLogDiagnostics: true,
    redirect: (context, state) {
      final authenticated = isAuthenticated();
      final onLogin = state.matchedLocation == '/login';
      if (!authenticated && !onLogin) return '/login';
      if (authenticated && onLogin) return '/app';
      return null;
    },
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: const Color(0xFF080D18),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded, color: Color(0xFFD8B56D), size: 42),
                const SizedBox(height: 16),
                const Text('Unable to open this page', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(state.error?.toString() ?? 'The requested route could not be found.', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF91A0B8))),
                const SizedBox(height: 20),
                FilledButton(onPressed: () => context.go('/login'), child: const Text('Return to sign in')),
              ],
            ),
          ),
        ),
      ),
    ),
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(path: '/app', builder: (context, state) => const AppShell()),
      GoRoute(path: '/terminal', redirect: (_, __) => '/app'),
      GoRoute(path: '/broker-accounts', redirect: (_, __) => '/app'),
      GoRoute(path: '/groups', redirect: (_, __) => '/app'),
      GoRoute(path: '/watchlists', redirect: (_, __) => '/app'),
    ],
  );
}
