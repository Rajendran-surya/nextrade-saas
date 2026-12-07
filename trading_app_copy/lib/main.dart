import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/api/api_client.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_controller.dart';
import 'core/theme/app_preferences.dart';
import 'core/providers/auth_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };

  ErrorWidget.builder = (details) => Material(
    color: const Color(0xFF080D18),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFFF6B78), size: 42),
            const SizedBox(height: 12),
            const Text('A screen failed to load', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(details.exceptionAsString(), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF91A0B8))),
          ],
        ),
      ),
    ),
  );

  runApp(const ProviderScope(child: TradingApp()));
}

class TradingApp extends ConsumerStatefulWidget {
  const TradingApp({super.key});

  @override
  ConsumerState<TradingApp> createState() => _TradingAppState();
}

class _TradingAppState extends ConsumerState<TradingApp> {
  static const _idleLimit = Duration(minutes: 15);
  late final ValueNotifier<int> _routerRefresh;
  late final GoRouter _router;
  ProviderSubscription<AuthState>? _authSubscription;
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    themeModeController.load();
    AppPreferences.instance.load();
    _routerRefresh = ValueNotifier<int>(0);
    _router = AppRouter.create(
      isAuthenticated: () => ref.read(authProvider).isAuthenticated,
      hasAcceptedRiskDisclaimer: () => ref.read(authProvider).hasAcceptedRiskDisclaimer,
      isInitializing: () => ref.read(authProvider).isInitializing,
      refreshListenable: _routerRefresh,
    );
    ApiClient.onSessionExpired = _expireSession;
    _authSubscription = ref.listenManual<AuthState>(authProvider, (previous, next) {
      if (previous?.isAuthenticated != next.isAuthenticated ||
          previous?.isInitializing != next.isInitializing) {
        _routerRefresh.value++;
      }
      if (next.isAuthenticated) {
        _resetIdleTimer();
      } else {
        _idleTimer?.cancel();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(authProvider.notifier).restoreSession();
      if (ref.read(authProvider).isAuthenticated) _resetIdleTimer();
    });
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    if (!ref.read(authProvider).isAuthenticated) return;
    _idleTimer = Timer(_idleLimit, _expireSession);
  }

  Future<void> _expireSession() async {
    _idleTimer?.cancel();
    if (!ref.read(authProvider).isAuthenticated) return;
    await ref.read(authProvider.notifier).expireSession();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _resetIdleTimer();
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    ApiClient.onSessionExpired = null;
    _authSubscription?.close();
    _router.dispose();
    _routerRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferences.instance,
      builder: (context, _) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeModeController,
        builder: (context, mode, _) => MaterialApp.router(
          title: AppPreferences.instance.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(context, preferences: AppPreferences.instance),
          darkTheme: AppTheme.dark(context, preferences: AppPreferences.instance),
          themeMode: mode,
          routerConfig: _router,
          builder: (context, child) => Listener(
            onPointerDown: (_) => _resetIdleTimer(),
            onPointerMove: (_) => _resetIdleTimer(),
            onPointerSignal: (_) => _resetIdleTimer(),
            child: Focus(
              autofocus: true,
              onKeyEvent: _onKeyEvent,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(AppPreferences.instance.fontScale)),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
