import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_provider.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _tenant = TextEditingController(text: 'platform');
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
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
              flex: 6,
              child: Container(
                padding: const EdgeInsets.all(54),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [const Color(0xFF0B1830), const Color(0xFF101F39), cs.surface],
                    stops: const [0, .62, 1],
                  ),
                  border: Border(right: BorderSide(color: theme.dividerColor)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                ]),
              ),
            ),
          Expanded(
            flex: 5,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Container(
                    padding: EdgeInsets.all(wide ? 30 : 0),
                    decoration: wide ? BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: theme.dividerColor), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 35, offset: const Offset(0, 18))]) : null,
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
