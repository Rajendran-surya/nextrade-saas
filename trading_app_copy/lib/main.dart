import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_controller.dart';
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
  late final ValueNotifier<int> _routerRefresh;
  late final GoRouter _router;
  ProviderSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    themeModeController.load();
    _routerRefresh = ValueNotifier<int>(0);
    _router = AppRouter.create(
      isAuthenticated: () => ref.read(authProvider).isAuthenticated,
      refreshListenable: _routerRefresh,
    );
    _authSubscription = ref.listenManual<AuthState>(authProvider, (previous, next) {
      if (previous?.isAuthenticated != next.isAuthenticated) {
        _routerRefresh.value++;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(authProvider.notifier).restoreSession();
    });
  }

  @override
  void dispose() {
    _authSubscription?.close();
    _router.dispose();
    _routerRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeController,
      builder: (context, mode, _) => MaterialApp.router(
        title: 'NextraTrade',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(context),
        darkTheme: AppTheme.dark(context),
        themeMode: mode,
        routerConfig: _router,
      ),
    );
  }
}
