import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api/trading_service.dart';

class BrokerLoginPage extends StatefulWidget {
  final Map<String, dynamic> account;
  const BrokerLoginPage({super.key, required this.account});

  @override
  State<BrokerLoginPage> createState() => _BrokerLoginPageState();
}

class _BrokerLoginPageState extends State<BrokerLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _totp = TextEditingController();
  bool _connecting = false;
  String? _error;

  @override
  void dispose() {
    _totp.dispose();
    super.dispose();
  }

  String _message(Object error) {
    if (error is DioException) {
      final body = error.response?.data;
      if (body is Map) {
        final nested = body['error'];
        if (nested is Map && nested['message'] != null) return nested['message'].toString();
        if (body['message'] != null) return body['message'].toString();
      }
      return error.message ?? 'Unable to connect to Angel One';
    }
    return error.toString();
  }

  Future<void> _connect() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _connecting = true; _error = null; });
    try {
      await TradingService().connectBrokerAccountWithTotp(
        widget.account['id'].toString(),
        _totp.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() { _error = _message(error); _connecting = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accountName = (widget.account['accountName'] ?? 'Angel One account').toString();
    final clientId = (widget.account['clientId'] ?? '—').toString();
    final lastLogin = DateTime.tryParse(widget.account['lastLoginAt']?.toString() ?? '')?.toLocal();
    final now = DateTime.now();
    final connectedToday = widget.account['authStatus'] == 'AUTHENTICATED' &&
        widget.account['connectionStatus'] == 'CONNECTED' &&
        lastLogin != null && lastLogin.year == now.year && lastLogin.month == now.month && lastLogin.day == now.day;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect broker'),
        centerTitle: false,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [cs.primary.withValues(alpha: .30), cs.surfaceContainerHighest.withValues(alpha: .72)],
                      ),
                      border: Border.all(color: cs.primary.withValues(alpha: .25)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 54, height: 54,
                          decoration: BoxDecoration(color: cs.primary.withValues(alpha: .16), borderRadius: BorderRadius.circular(17)),
                          child: Icon(Icons.account_balance, color: cs.primary, size: 28),
                        ),
                        const SizedBox(height: 22),
                        const Text('ANGEL ONE · SMARTAPI', style: TextStyle(fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.w900, color: Color(0xFF91A0B8))),
                        const SizedBox(height: 8),
                        const Text('Secure broker login', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.5)),
                        const SizedBox(height: 8),
                        Text('Authenticate your broker account to enable live quotes, market candles and account activity.', style: TextStyle(fontSize: 13, height: 1.5, color: Theme.of(context).hintColor)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('ACCOUNT DETAILS', style: TextStyle(fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w900, color: Color(0xFF91A0B8))),
                          const SizedBox(height: 14),
                          Row(children: [
                            CircleAvatar(backgroundColor: cs.primary.withValues(alpha: .12), child: Icon(Icons.person_outline, color: cs.primary)),
                            const SizedBox(width: 12),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(accountName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              const SizedBox(height: 3),
                              Text('Client ID  ·  $clientId', style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
                            ])),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                              decoration: BoxDecoration(color: (connectedToday ? Colors.green : Colors.orange).withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
                              child: Text(connectedToday ? 'CONNECTED TODAY' : 'LOGIN REQUIRED', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: connectedToday ? Colors.green : Colors.orange)),
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('AUTHENTICATOR CODE', style: TextStyle(fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w900, color: Color(0xFF91A0B8))),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _totp,
                          autofocus: true,
                          enabled: !_connecting,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 27, letterSpacing: 12, fontWeight: FontWeight.w800, fontFeatures: []),
                          decoration: InputDecoration(
                            hintText: '••••••',
                            prefixIcon: const Icon(Icons.password_outlined),
                            counterText: '',
                            helperText: 'Enter the current 6-digit code from your authenticator app.',
                            filled: true,
                            fillColor: cs.surfaceContainerHighest.withValues(alpha: .55),
                          ),
                          validator: (value) => value == null || !RegExp(r'^\d{6}$').hasMatch(value.trim()) ? 'Enter a valid 6-digit authenticator code' : null,
                          onFieldSubmitted: (_) => _connecting ? null : _connect(),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: cs.error.withValues(alpha: .10), borderRadius: BorderRadius.circular(12), border: Border.all(color: cs.error.withValues(alpha: .25))),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Icon(Icons.error_outline, color: cs.error, size: 18),
                              const SizedBox(width: 9),
                              Expanded(child: Text(_error!, style: TextStyle(color: cs.error, fontSize: 12))),
                            ]),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _connecting ? null : _connect,
                            icon: _connecting
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.lock_open_rounded),
                            label: Text(_connecting ? 'Connecting securely…' : 'Connect Angel One'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: .55), borderRadius: BorderRadius.circular(14)),
                    child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.shield_outlined, size: 19, color: Color(0xFF55B88A)),
                      SizedBox(width: 10),
                      Expanded(child: Text('Your authenticator code is sent only for this login attempt and is not stored. Never share your PIN, API key or TOTP with anyone.', style: TextStyle(fontSize: 11, height: 1.45))),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: _connecting ? null : () => Navigator.of(context).maybePop(false),
                    icon: const Icon(Icons.arrow_back, size: 17),
                    label: const Text('Back to broker accounts'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
