import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_provider.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override ConsumerState<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends ConsumerState<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _tenant = TextEditingController(text: 'platform');
  bool _busy = false;
  bool _obscure = true;
  @override void dispose() { _email.dispose(); _password.dispose(); _tenant.dispose(); super.dispose(); }
  Future<void> _login() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty || _tenant.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final ok = await ref.read(authProvider.notifier).login(_email.text.trim(), _password.text, _tenant.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) context.go('/app');
  }
  @override Widget build(BuildContext context) {
    final error = ref.watch(authProvider).error;
    return Scaffold(backgroundColor: const Color(0xFF080D18), body: LayoutBuilder(builder: (context, size) => Row(children: [
      if (size.maxWidth > 760) Expanded(flex: 6, child: Container(padding: const EdgeInsets.all(54), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF101E36), Color(0xFF080D18)])), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Spacer(), Container(width: 54, height: 54, decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF4D8DFF), Color(0xFFD8B56D)]), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.candlestick_chart_rounded, color: Colors.white, size: 28)), const SizedBox(height: 24), const Text('NEXTRADE', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 3)), const SizedBox(height: 10), const Text('Precision execution.\nIntelligent trading infrastructure.', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 20, height: 1.5)), const Spacer(), const Text('MULTI-ASSET · MULTI-BROKER · MULTI-TENANT', style: TextStyle(color: Color(0xFFD8B56D), fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w800)), const SizedBox(height: 12), const Text('Institutional-grade workflow for modern trading teams.', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 12)),
      ]))),
      Expanded(flex: 5, child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(28), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 390), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Welcome back', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)), const SizedBox(height: 7), const Text('Sign in to your trading workspace', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 12)), const SizedBox(height: 32), const Text('EMAIL ADDRESS', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1)), const SizedBox(height: 8), TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'name@company.com', prefixIcon: Icon(Icons.mail_outline))), const SizedBox(height: 18), const Text('PASSWORD', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1)), const SizedBox(height: 8), TextField(controller: _password, obscureText: _obscure, onSubmitted: (_) => _login(), decoration: InputDecoration(hintText: 'Enter your password', prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(onPressed: () => setState(() => _obscure = !_obscure), icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined)))), const SizedBox(height: 18), const Text('TENANT / WORKSPACE', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1)), const SizedBox(height: 8), TextField(controller: _tenant, decoration: const InputDecoration(hintText: 'platform', prefixIcon: Icon(Icons.domain_outlined))), if (error != null) ...[const SizedBox(height: 14), Text(error, style: const TextStyle(color: Color(0xFFFF6B78), fontSize: 11))], const SizedBox(height: 24), SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: _busy ? null : _login, child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Sign in', style: TextStyle(fontWeight: FontWeight.w800)))), const SizedBox(height: 18), const Center(child: Text('Secure access · Session protected', style: TextStyle(color: Color(0xFF91A0B8), fontSize: 10))),
      ]))))),
    ])));
  }
}
