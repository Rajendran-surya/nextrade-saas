import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_preferences.dart';
import '../../core/services/storage_service.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> with SingleTickerProviderStateMixin {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _tenant = TextEditingController(text: 'platform');
  bool _busy = false;
  bool _obscure = true;
  bool _rememberMe = true;
  late final AnimationController _motion;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();
    _loadSavedCredentials();
  }

  @override
  void dispose() {
    _motion.dispose();
    _email.dispose();
    _password.dispose();
    _tenant.dispose();
    super.dispose();
  }

  Future<void> _loadSavedCredentials() async {
    try {
      final saved = await StorageService.getLoginCredentials();
      if (!mounted) return;
      if ((saved['email'] ?? '').isNotEmpty || (saved['password'] ?? '').isNotEmpty) {
        setState(() {
          _email.text = saved['email'] ?? '';
          _password.text = saved['password'] ?? '';
          _tenant.text = saved['tenantId']?.isNotEmpty == true ? saved['tenantId']! : 'platform';
          _rememberMe = true;
        });
      }
    } catch (_) {
      // Keep the sign-in form usable if browser secure storage is unavailable.
    }
  }

  Future<void> _login() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty || _tenant.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final ok = await ref.read(authProvider.notifier).login(
      _email.text.trim(), _password.text, _tenant.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      if (_rememberMe) {
        await StorageService.saveLoginCredentials(email: _email.text.trim(), password: _password.text, tenantId: _tenant.text.trim());
      } else {
        await StorageService.clearLoginCredentials();
      }
      if (mounted) context.go('/app');
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = ref.watch(authProvider).error;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width > 900;
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      body: Stack(children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _motion,
            builder: (context, _) => CustomPaint(
              painter: _TradingVisualPainter(progress: _motion.value),
            ),
          ),
        ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 54 : 22, vertical: 24),
              child: Row(children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF007ACC).withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF75BEFF).withValues(alpha: .24)),
                  ),
                  child: AppPreferences.instance.logoBytes == null ? const Icon(Icons.candlestick_chart_rounded, color: Color(0xFF75BEFF), size: 24) : ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(AppPreferences.instance.logoBytes!, fit: BoxFit.contain)),
                ),
                const SizedBox(width: 13),
                Text(AppPreferences.instance.appName.toUpperCase(), style: const TextStyle(
                  color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 2)),
                const Spacer(),
                const Text('SECURE TRADING WORKSPACE', style: TextStyle(
                  color: Color(0xFF9DA5B4), fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
              ]),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 54 : 22, vertical: 20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1260),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (wide) Expanded(
                          flex: 6,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 70),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Text('Trade with clarity.\nExecute with confidence.',
                                  style: TextStyle(color: Colors.white, fontSize: 43,
                                    height: 1.15, fontWeight: FontWeight.w900, letterSpacing: -1.2)),
                                SizedBox(height: 18),
                                SizedBox(width: 470, child: Text(
                                  'One workspace for live markets, connected broker accounts and precise multi-account execution.',
                                  style: TextStyle(color: Color(0xFFCCCCCC), fontSize: 14, height: 1.7))),
                                SizedBox(height: 28),
                                Text('LIVE MARKETS   ·   MULTI-BROKER   ·   SECURE EXECUTION',
                                  style: TextStyle(color: Color(0xFF75BEFF), fontSize: 10,
                                    fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          flex: wide ? 4 : 1,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 430),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Welcome back', style: TextStyle(
                                    color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 7),
                                  const Text('Sign in to your trading workspace',
                                    style: TextStyle(color: Color(0xFFCCCCCC), fontSize: 13)),
                                  const SizedBox(height: 30),
                                  _fieldLabel('EMAIL ADDRESS', theme),
                                  const SizedBox(height: 8),
                                  TextField(controller: _email, keyboardType: TextInputType.emailAddress,
                                    style: const TextStyle(color: Colors.white),
                                    decoration: _loginDecoration('name@company.com', Icons.mail_outline)),
                                  const SizedBox(height: 18),
                                  _fieldLabel('PASSWORD', theme),
                                  const SizedBox(height: 8),
                                  TextField(controller: _password, obscureText: _obscure,
                                    onSubmitted: (_) => _login(), style: const TextStyle(color: Colors.white),
                                    decoration: _loginDecoration('Enter your password', Icons.lock_outline,
                                      suffix: IconButton(
                                        onPressed: () => setState(() => _obscure = !_obscure),
                                        icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                          color: const Color(0xFF9DA5B4))))),
                                  const SizedBox(height: 10),
                                  Theme(data: theme.copyWith(unselectedWidgetColor: const Color(0xFF9DA5B4)), child: CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    controlAffinity: ListTileControlAffinity.leading,
                                    activeColor: const Color(0xFF007ACC),
                                    checkColor: Colors.white,
                                    value: _rememberMe,
                                    onChanged: (value) => setState(() => _rememberMe = value ?? true),
                                    title: const Text('Remember me', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                                  )),
                                  const SizedBox(height: 8),
                                  _fieldLabel('TENANT / WORKSPACE', theme),
                                  const SizedBox(height: 8),
                                  TextField(controller: _tenant, style: const TextStyle(color: Colors.white),
                                    decoration: _loginDecoration('platform', Icons.domain_outlined)),
                                  if (error != null) ...[
                                    const SizedBox(height: 14),
                                    Container(width: double.infinity, padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(color: cs.error.withValues(alpha: .12),
                                        borderRadius: BorderRadius.circular(9),
                                        border: Border.all(color: cs.error.withValues(alpha: .35))),
                                      child: Text(error, style: TextStyle(color: cs.error, fontSize: 11))),
                                  ],
                                  const SizedBox(height: 24),
                                  SizedBox(width: double.infinity, height: 50,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(0xFF007ACC),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))),
                                      onPressed: _busy ? null : _login,
                                      child: _busy
                                        ? const SizedBox(width: 18, height: 18,
                                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : Text('Sign in to ${AppPreferences.instance.appName}',
                                            style: TextStyle(fontWeight: FontWeight.w800)))),
                                  const SizedBox(height: 18),
                                  const Center(child: Text('Secure access  ·  Session protected',
                                    style: TextStyle(color: Color(0xFF9DA5B4), fontSize: 10))),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text('${AppPreferences.instance.appName.toUpperCase()}  ©  SECURE MULTI-BROKER TRADING',
                style: TextStyle(color: const Color(0xFF9DA5B4).withValues(alpha: .72),
                  fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ]),
    );
  }

  InputDecoration _loginDecoration(String hint, IconData icon, {Widget? suffix}) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF858585), fontSize: 12),
    prefixIcon: Icon(icon, color: const Color(0xFF9DA5B4), size: 19),
    suffixIcon: suffix,
    filled: true,
    fillColor: const Color(0xFF3C3C3C).withValues(alpha: .76),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: BorderSide(color: const Color(0xFF75BEFF).withValues(alpha: .19))),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xFF007ACC), width: 1.3)),
  );

  Widget _featurePill(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .055), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: .10))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: const Color(0xFF75BEFF)), const SizedBox(width: 7), Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700))]),
  );

  Widget _fieldLabel(String value, ThemeData theme) => Text(value,
    style: TextStyle(color: theme.hintColor, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1));
}


class _TradingVisualPainter extends CustomPainter {
  final double progress;
  const _TradingVisualPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .29, size.height * .48);
    final radius = math.min(size.width, size.height) * .24;
    final glow = Paint()..shader = RadialGradient(colors: [
      const Color(0xFF007ACC).withValues(alpha: .22),
      const Color(0xFF007ACC).withValues(alpha: .07),
      Colors.transparent,
    ]).createShader(Rect.fromCircle(center: center, radius: radius * 2.1));
    canvas.drawCircle(center, radius * 2.1, glow);

    final orbit = Paint()
      ..color = const Color(0xFF75BEFF).withValues(alpha: .23)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate((progress * math.pi * 2) * (i.isEven ? 1 : -1) * .16 + i * .7);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: radius * (2.0 + i * .45), height: radius * (.62 + i * .18)), orbit);
      canvas.restore();
    }

    final sphere = Paint()
      ..shader = const RadialGradient(center: Alignment(-.35, -.42), radius: .95, colors: [
        Color(0xFFB9D6FF), Color(0xFF4F8FEA), Color(0xFF252526), Color(0xFF1E1E1E),
      ]).createShader(Rect.fromCircle(center: center, radius: radius * .54));
    canvas.drawCircle(center, radius * .54, sphere);
    canvas.drawCircle(center.translate(-radius * .16, -radius * .19), radius * .10,
      Paint()..color = Colors.white.withValues(alpha: .20)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));

    final chartRect = Rect.fromLTWH(size.width * .12, size.height * .69, size.width * .78, size.height * .16);
    final grid = Paint()..color = const Color(0xFF5A5A5A).withValues(alpha: .12)..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = chartRect.top + chartRect.height * i / 3;
      canvas.drawLine(Offset(chartRect.left, y), Offset(chartRect.right, y), grid);
    }
    final bars = Paint()..strokeWidth = 3..strokeCap = StrokeCap.round;
    final count = 22;
    for (var i = 0; i < count; i++) {
      final x = chartRect.left + chartRect.width * (i + .5) / count;
      final wave = math.sin(i * .72 + progress * math.pi * 2) * .22;
      final base = chartRect.top + chartRect.height * (.52 - wave);
      final rising = i % 4 != 0;
      bars.color = (rising ? const Color(0xFF4EC9B0) : const Color(0xFFF14C4C)).withValues(alpha: .72);
      canvas.drawLine(Offset(x, base - chartRect.height * .13), Offset(x, base + chartRect.height * .13), bars);
      final body = Rect.fromCenter(center: Offset(x, base), width: 5, height: chartRect.height * .12);
      canvas.drawRRect(RRect.fromRectAndRadius(body, const Radius.circular(1.5)), Paint()..color = bars.color);
    }

    final line = Path();
    for (var i = 0; i <= 60; i++) {
      final x = chartRect.left + chartRect.width * i / 60;
      final y = chartRect.top + chartRect.height * (.48 - .19 * math.sin(i * .14 + progress * math.pi * 2) - .06 * math.cos(i * .39));
      if (i == 0) { line.moveTo(x, y); } else { line.lineTo(x, y); }
    }
    canvas.drawPath(line, Paint()..color = const Color(0xFF75BEFF).withValues(alpha: .85)..style = PaintingStyle.stroke..strokeWidth = 1.8);
    for (var i = 0; i < 9; i++) {
      final angle = progress * math.pi * 2 + i * math.pi * 2 / 9;
      final point = center + Offset(math.cos(angle) * radius * 1.12, math.sin(angle) * radius * .42);
      canvas.drawCircle(point, 2.2, Paint()..color = const Color(0xFFCCCCCC).withValues(alpha: .8));
    }
  }

  @override
  bool shouldRepaint(covariant _TradingVisualPainter oldDelegate) => oldDelegate.progress != progress;
}
