import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_provider.dart';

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
  late final AnimationController _motion;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();
  }

  @override
  void dispose() {
    _motion.dispose();
    _email.dispose();
    _password.dispose();
    _tenant.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty || _tenant.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final ok = await ref.read(authProvider.notifier).login(
      _email.text.trim(), _password.text, _tenant.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) context.go('/app');
  }

  @override
  Widget build(BuildContext context) {
    final error = ref.watch(authProvider).error;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width > 760;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Row(children: [
          if (wide)
            Expanded(
              flex: 7,
              child: Container(
                width: double.infinity,
                height: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 48),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [const Color(0xFF0B1830), const Color(0xFF101F39), cs.surface],
                    stops: const [0, .62, 1],
                  ),
                  border: Border(right: BorderSide(color: theme.dividerColor)),
                ),
                child: Stack(children: [
                  Positioned.fill(child: AnimatedBuilder(animation: _motion, builder: (context, _) => CustomPaint(
                    painter: _TradingVisualPainter(progress: _motion.value),
                  ))),
                  Padding(padding: const EdgeInsets.all(2), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 48, height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [cs.primary, cs.secondary]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.candlestick_chart_rounded, color: Colors.white, size: 25),
                    ),
                    const SizedBox(width: 14),
                    Text('NEXTRADE', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 2)),
                  ]),
                  const Spacer(),
                  Text('Precision execution.\nIntelligent trading infrastructure.',
                    style: const TextStyle(color: Colors.white, fontSize: 36, height: 1.22, fontWeight: FontWeight.w900, letterSpacing: -.8)),
                  const SizedBox(height: 18),
                  Text('One powerful workspace for market insights, multi-broker connectivity and precise order execution.',
                    style: TextStyle(color: const Color(0xFFB5C3D8), fontSize: 14, height: 1.7)),
                  const SizedBox(height: 28),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    _featurePill(Icons.candlestick_chart_rounded, 'Live market terminal'),
                    _featurePill(Icons.account_tree_rounded, 'Multi-account execution'),
                    _featurePill(Icons.shield_rounded, 'Secure workspace'),
                  ]),
                  const Spacer(),
                  Text('MULTI-ASSET  ·  MULTI-BROKER  ·  MULTI-TENANT',
                    style: TextStyle(color: cs.secondary, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  Text('Secure access for modern trading operations.',
                    style: TextStyle(color: theme.hintColor, fontSize: 11)),
                ])),
                ]),
              ),
            ),
          Expanded(
            flex: 5,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Container(
                    padding: EdgeInsets.all(wide ? 30 : 0),
                    decoration: wide ? BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [cs.surface, cs.surface.withValues(alpha: .96)]),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: cs.primary.withValues(alpha: .30), width: 1.1),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: .28), blurRadius: 48, spreadRadius: 2, offset: const Offset(0, 24)),
                        BoxShadow(color: cs.primary.withValues(alpha: .10), blurRadius: 30, spreadRadius: -8, offset: const Offset(0, 8)),
                        const BoxShadow(color: Colors.white10, blurRadius: 1, offset: Offset(-1, -1)),
                      ],
                    ) : null,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (!wide) ...[
                      Row(children: [
                        Container(width: 42, height: 42,
                          decoration: BoxDecoration(gradient: LinearGradient(colors: [cs.primary, cs.secondary]), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.candlestick_chart_rounded, color: Colors.white)),
                        const SizedBox(width: 12),
                        Text('NEXTRADE', style: TextStyle(color: cs.onSurface, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                      ]),
                      const SizedBox(height: 36),
                    ],
                    if (wide) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: cs.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.lock_outline_rounded, size: 12, color: cs.primary),
                          const SizedBox(width: 6),
                          Text('SECURE TRADING ACCESS', style: TextStyle(color: cs.primary, fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w900)),
                        ]),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Text('Welcome back', style: TextStyle(color: cs.onSurface, fontSize: 29, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 7),
                    Text('Sign in to your trading workspace', style: TextStyle(color: theme.hintColor, fontSize: 13)),
                    const SizedBox(height: 30),
                    _fieldLabel('EMAIL ADDRESS', theme),
                    const SizedBox(height: 8),
                    TextField(controller: _email, keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(hintText: 'name@company.com', prefixIcon: Icon(Icons.mail_outline))),
                    const SizedBox(height: 18),
                    _fieldLabel('PASSWORD', theme),
                    const SizedBox(height: 8),
                    TextField(controller: _password, obscureText: _obscure, onSubmitted: (_) => _login(),
                      decoration: InputDecoration(hintText: 'Enter your password', prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined)))),
                    const SizedBox(height: 18),
                    _fieldLabel('TENANT / WORKSPACE', theme),
                    const SizedBox(height: 8),
                    TextField(controller: _tenant, decoration: const InputDecoration(hintText: 'platform', prefixIcon: Icon(Icons.domain_outlined))),
                    if (error != null) ...[
                      const SizedBox(height: 14),
                      Container(width: double.infinity, padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: cs.error.withValues(alpha: .08), borderRadius: BorderRadius.circular(10), border: Border.all(color: cs.error.withValues(alpha: .25))),
                        child: Text(error, style: TextStyle(color: cs.error, fontSize: 11))),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(width: double.infinity, height: 50,
                      child: FilledButton(onPressed: _busy ? null : _login,
                        child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Sign in to NexTrade', style: TextStyle(fontWeight: FontWeight.w800)))),
                    const SizedBox(height: 18),
                    Center(child: Text('Secure access  ·  Session protected', style: TextStyle(color: theme.hintColor, fontSize: 10))),
                  ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _featurePill(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .055), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: .10))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: const Color(0xFF8EB3FF)), const SizedBox(width: 7), Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700))]),
  );

  Widget _fieldLabel(String value, ThemeData theme) => Text(value,
    style: TextStyle(color: theme.hintColor, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1));
}


class _TradingVisualPainter extends CustomPainter {
  final double progress;
  const _TradingVisualPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .70, size.height * .48);
    final radius = math.min(size.width, size.height) * .24;
    final glow = Paint()..shader = RadialGradient(colors: [
      const Color(0xFF397BDB).withValues(alpha: .22),
      const Color(0xFF397BDB).withValues(alpha: .07),
      Colors.transparent,
    ]).createShader(Rect.fromCircle(center: center, radius: radius * 2.1));
    canvas.drawCircle(center, radius * 2.1, glow);

    final orbit = Paint()
      ..color = const Color(0xFF8DB6FF).withValues(alpha: .23)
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
        Color(0xFFB9D6FF), Color(0xFF4F8FEA), Color(0xFF15345F), Color(0xFF09182D),
      ]).createShader(Rect.fromCircle(center: center, radius: radius * .54));
    canvas.drawCircle(center, radius * .54, sphere);
    canvas.drawCircle(center.translate(-radius * .16, -radius * .19), radius * .10,
      Paint()..color = Colors.white.withValues(alpha: .20)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));

    final chartRect = Rect.fromLTWH(size.width * .12, size.height * .69, size.width * .78, size.height * .16);
    final grid = Paint()..color = const Color(0xFF8BA9D6).withValues(alpha: .12)..strokeWidth = 1;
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
      bars.color = (rising ? const Color(0xFF51D6AC) : const Color(0xFFFF8292)).withValues(alpha: .72);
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
    canvas.drawPath(line, Paint()..color = const Color(0xFF8DB6FF).withValues(alpha: .85)..style = PaintingStyle.stroke..strokeWidth = 1.8);
    for (var i = 0; i < 9; i++) {
      final angle = progress * math.pi * 2 + i * math.pi * 2 / 9;
      final point = center + Offset(math.cos(angle) * radius * 1.12, math.sin(angle) * radius * .42);
      canvas.drawCircle(point, 2.2, Paint()..color = const Color(0xFFB8D5FF).withValues(alpha: .8));
    }
  }

  @override
  bool shouldRepaint(covariant _TradingVisualPainter oldDelegate) => oldDelegate.progress != progress;
}
