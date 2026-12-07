import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import '../../features/authentication/login_page.dart';
import '../../features/authentication/risk_disclaimer_page.dart';
import '../../features/dashboard/app_shell.dart';

class AppRouter {
  static GoRouter create({
    required bool Function() isAuthenticated,
    required bool Function() hasAcceptedRiskDisclaimer,
    required bool Function() isInitializing,
    required Listenable refreshListenable,
  }) => GoRouter(
    initialLocation: '/loading',
    refreshListenable: refreshListenable,
    debugLogDiagnostics: kDebugMode,
    redirect: (context, state) {
      if (isInitializing()) {
        return state.matchedLocation == '/loading' ? null : '/loading';
      }
      final authenticated = isAuthenticated();
      final onLogin = state.matchedLocation == '/login';
      final onLoading = state.matchedLocation == '/loading';
      final onRiskDisclaimer = state.matchedLocation == '/risk-disclaimer';
      if (!authenticated && !onLogin) return '/login';
      if (authenticated && !hasAcceptedRiskDisclaimer() && !onRiskDisclaimer) return '/risk-disclaimer';
      if (authenticated && authRiskAcceptedPlaceholder && onRiskDisclaimer) return '/app';
      if (authenticated && (onLogin || onLoading)) return '/app';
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
      GoRoute(
        path: '/loading',
        builder: (context, state) => const Scaffold(
          backgroundColor: Color(0xFF0B1018),
          body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF4C8DFF))),
              SizedBox(height: 16),
              Text('NEXTRADE', style: TextStyle(color: Color(0xFFDCE4EF), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2)),
              SizedBox(height: 5),
              Text('RESTORING SECURE SESSION', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 9, letterSpacing: 1.2)),
            ]),
          ),
        ),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(path: '/risk-disclaimer', builder: (context, state) => const RiskDisclaimerPage()),
      GoRoute(path: '/app', builder: (context, state) => const AppShell()),
      GoRoute(path: '/terminal', redirect: (_, __) => '/app'),
      GoRoute(path: '/broker-accounts', redirect: (_, __) => '/app'),
      GoRoute(path: '/groups', redirect: (_, __) => '/app'),
      GoRoute(path: '/watchlists', redirect: (_, __) => '/app'),
    ],
  );
}
