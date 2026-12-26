import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/trading_service.dart';

class BrokerAccountListPage extends ConsumerStatefulWidget {
  const BrokerAccountListPage({super.key});
  @override
  ConsumerState<BrokerAccountListPage> createState() => _BrokerAccountListPageState();
}

class _BrokerAccountListPageState extends ConsumerState<BrokerAccountListPage> {
  final _service = TradingService();
  List<dynamic> accounts = [];
  List<dynamic> brokers = [];
  bool loading = true;
  String? error;

  dynamic _data(dynamic response) {
    final raw = response is Response ? response.data : response;
    return raw is Map && raw.containsKey('data') ? raw['data'] : raw;
  }

  bool _isValidIpv4(String value) {
    final parts = value.split('.');
    if (parts.length != 4) return false;
    for (final part in parts) {
      if (part.isEmpty || !RegExp(r'^\\d{1,3}
    if (e is DioException) {
      final body = e.response?.data;
      if (body is Map && body['error'] is Map) return body['error']['message']?.toString() ?? e.message ?? 'Request failed';
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final values = await Future.wait([_service.getBrokerAccounts(), _service.getBrokers()]);
      if (!mounted) return;
      setState(() {
        accounts = (_data(values[0]) as List?) ?? [];
        brokers = ((_data(values[1]) as List?) ?? []).where((b) => b is Map && b['code'] == 'ANGELONE').toList();
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { error = _message(e); loading = false; });
    }
  }

  Future<void> _createAccount() async {
    if (brokers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Angel One is not enabled in broker settings.')));
      return;
    }
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController();
    final client = TextEditingController();
    final apiKey = TextEditingController();
    final pin = TextEditingController();
    final staticIp = TextEditingController();
    String? brokerId = brokers.first['id']?.toString();
    bool saving = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Add Angel One account'),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: brokerId,
              decoration: const InputDecoration(labelText: 'Broker'),
              items: brokers.map((b) => DropdownMenuItem<String>(value: b['id'].toString(), child: Text((b['displayName'] ?? b['name'] ?? b['code']).toString()))).toList(),
              onChanged: (v) => setDialogState(() => brokerId = v),
            ),
            const SizedBox(height: 10),
            TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Account display name', prefixIcon: Icon(Icons.badge_outlined)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter an account name' : null),
            const SizedBox(height: 10),
            TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Angel One client ID', prefixIcon: Icon(Icons.person_outline)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Client ID is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: apiKey, decoration: const InputDecoration(labelText: 'SmartAPI key', prefixIcon: Icon(Icons.key_outlined)), validator: (v) => (v == null || v.trim().isEmpty) ? 'API key is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: pin, obscureText: true, decoration: const InputDecoration(labelText: 'Trading PIN', prefixIcon: Icon(Icons.lock_outline)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Trading PIN is required' : null),
            const SizedBox(height: 10),
            TextFormField(
              controller: staticIp,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Registered Static Public IP *',
                hintText: 'IPv4 or IPv6 address',
                prefixIcon: Icon(Icons.language_outlined),
                helperText: 'Must match a public IP registered with Angel One SmartAPI.',
              ),
              validator: (value) {
                final ip = (value ?? '').trim();
                if (!_isValidIpAddress(ip)) {
                  return 'Enter a valid public IPv4 or IPv6 address';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.shield_outlined, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('Credentials are encrypted before storage. Your TOTP is requested only during connection and is not saved.', style: TextStyle(fontSize: 12))),
              ]),
            ),
          ]),
        ))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: saving ? null : () async {
              if (!formKey.currentState!.validate() || brokerId == null) return;
              setDialogState(() => saving = true);
              try {
                await _service.createBrokerAccount({
                  'brokerId': brokerId, 'accountName': name.text.trim(),
                  'clientId': client.text.trim(), 'apiKey': apiKey.text.trim(),
                  'pin': pin.text, 'staticIp': staticIp.text.trim(),
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                await _load();
              } catch (e) {
                setDialogState(() => saving = false);
                if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
              }
            },
            icon: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
            label: Text(saving ? 'Saving…' : 'Save account'),
          ),
        ],
      ),
    ));
    name.dispose(); client.dispose(); apiKey.dispose(); pin.dispose(); staticIp.dispose();
  }

  Future<void> _editAccount(Map<String, dynamic> account) async {
    final name = TextEditingController(text: account['accountName']?.toString() ?? '');
    final client = TextEditingController(text: account['clientId']?.toString() ?? '');
    final staticIp = TextEditingController(text: account['staticIp']?.toString() ?? '');
    final key = GlobalKey<FormState>();
    bool saving = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Edit broker account'),
        content: SizedBox(width: 440, child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Account name'), validator: (v) => v == null || v.trim().isEmpty ? 'Account name is required' : null),
          const SizedBox(height: 10),
          TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Client ID'), validator: (v) => v == null || v.trim().isEmpty ? 'Client ID is required' : null),
          const SizedBox(height: 10),
          TextFormField(controller: staticIp, decoration: const InputDecoration(labelText: 'Registered static IP')),
        ]))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: saving ? null : () async {
            if (!key.currentState!.validate()) return;
            setDialogState(() => saving = true);
            try {
              await _service.updateBrokerAccount(account['id'].toString(), {'accountName': name.text.trim(), 'clientId': client.text.trim(), 'staticIp': staticIp.text.trim().isEmpty ? null : staticIp.text.trim()});
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              await _load();
            } catch (e) {
              setDialogState(() => saving = false);
              if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
            }
          }, child: Text(saving ? 'Saving…' : 'Save changes')),
        ],
      ),
    ));
    name.dispose(); client.dispose(); staticIp.dispose();
  }

  Future<void> _deleteAccount(Map<String, dynamic> account) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Remove broker account?'),
      content: Text('Remove "${account['accountName'] ?? account['clientId'] ?? 'this account'}" from NexTrade? This disables the account in this tenant; it does not close broker positions.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: Colors.red), child: const Text('Remove account')),
      ],
    ));
    if (confirmed != true) return;
    try { await _service.deleteBrokerAccount(account['id'].toString()); await _load(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
  }
  Future<void> _updateSavedCredentials(Map<String, dynamic> account) async {
    final apiKey = TextEditingController();
    final pin = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Update saved broker credentials'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                  controller: apiKey,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New SmartAPI key', prefixIcon: Icon(Icons.key_outlined)),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the API key to replace the saved key' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'New trading PIN', prefixIcon: Icon(Icons.lock_outline)),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the trading PIN to replace the saved PIN' : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Credentials are encrypted and saved to this broker account. They are not displayed again. Your current TOTP is requested separately whenever you connect.',
                  style: TextStyle(fontSize: 11, height: 1.4),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: saving ? null : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => saving = true);
                try {
                  await _service.updateBrokerAccount(account['id'].toString(), {
                    'apiKey': apiKey.text.trim(),
                    'apiSecret': pin.text,
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Broker credentials encrypted and saved')));
                    await _load();
                  }
                } catch (e) {
                  setDialogState(() => saving = false);
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
                  }
                }
              },
              child: Text(saving ? 'Saving…' : 'Save credentials'),
            ),
          ],
        ),
      ),
    );
    apiKey.dispose();
    pin.dispose();
  }

  Future<void> _connect(Map account) async {
    final totp = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool connecting = false;
    String? loginError;
    final connected = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Connect Angel One'),
          content: SizedBox(
            width: 380,
            child: Form(
              key: formKey,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((account['accountName'] ?? 'Angel One account').toString(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Client ID · ${account['clientId'] ?? '—'}',
                  style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
                const SizedBox(height: 18),
                TextFormField(
                  controller: totp,
                  autofocus: true,
                  enabled: !connecting,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  decoration: const InputDecoration(
                    labelText: '6-digit authenticator code',
                    hintText: '000000',
                    counterText: '',
                  ),
                  validator: (value) => value == null || !RegExp(r'^\d{6}$').hasMatch(value.trim())
                    ? 'Enter the current 6-digit TOTP code' : null,
                ),
                if (loginError != null) ...[
                  const SizedBox(height: 10),
                  Text(loginError!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11)),
                ],
                const SizedBox(height: 4),
                Text('Your TOTP is used only for this login and is not saved.',
                  style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: connecting ? null : () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: connecting ? null : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() { connecting = true; loginError = null; });
                try {
                  await _service.connectBrokerAccountWithTotp(account['id'].toString(), totp.text.trim());
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (error) {
                  setDialogState(() { connecting = false; loginError = _message(error); });
                }
              },
              child: connecting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
    totp.dispose();
    if (connected == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Angel One connected successfully')),
      );
      await _load();
    }
  }

  Widget _statusChip(bool connected) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: (connected ? Colors.green : Colors.orange).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: (connected ? Colors.green : Colors.orange).withValues(alpha: .35)),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(connected ? Icons.check_circle : Icons.circle_outlined, size: 14, color: connected ? Colors.green : Colors.orange),
      const SizedBox(width: 6),
      Text(connected ? 'Connected' : 'Not connected', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: connected ? Colors.green : Colors.orange)),
    ]),
  );

  Widget _hero(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: cs.primary, width: 3)),
      ),
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: cs.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(7)), child: Icon(Icons.account_balance, color: cs.primary, size: 22)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Broker connections', style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('Manage account credentials, daily authentication and connection status.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11)),
        ])),
        const SizedBox(width: 10),
        if (MediaQuery.sizeOf(context).width > 560)
          FilledButton.icon(onPressed: _createAccount, icon: const Icon(Icons.add, size: 16), label: const Text('Add account')),
      ]),
    );
  }

  bool _isConnectedToday(Map<String, dynamic> account) {
    if (account['authStatus'] != 'AUTHENTICATED' || account['connectionStatus'] != 'CONNECTED' || account['accountStatus'] != 'ACTIVE') return false;
    final lastLogin = DateTime.tryParse(account['lastLoginAt']?.toString() ?? '')?.toLocal();
    if (lastLogin == null) return false;
    final now = DateTime.now();
    return lastLogin.year == now.year && lastLogin.month == now.month && lastLogin.day == now.day;
  }

  Widget _accountCard(Map<String, dynamic> account) {
    final broker = account['broker'] is Map ? account['broker'] as Map : {};
    final connected = _isConnectedToday(account);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .6))),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)), child: Icon(Icons.show_chart, color: Theme.of(context).colorScheme.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((account['accountName'] ?? 'Broker account').toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 3),
            Text('${broker['displayName'] ?? broker['name'] ?? 'Angel One'}  ·  ${account['clientId'] ?? 'Client ID unavailable'}', style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
          ])),
          _statusChip(connected),
          PopupMenuButton<String>(
            tooltip: 'Account actions',
            onSelected: (action) {
              if (action == 'edit') _editAccount(account);
              if (action == 'credentials') _updateSavedCredentials(account);
              if (action == 'delete') _deleteAccount(account);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit account details')),
              PopupMenuItem(value: 'credentials', child: Text('Update credentials')),
              PopupMenuItem(value: 'delete', child: Text('Remove account')),
            ],
          ),
        ]),
        if (account['staticIpServer'] is Map) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              const Icon(Icons.router_outlined, size: 17),
              const SizedBox(width: 8),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Assigned static IP · ${account['staticIpServer']['ipFamily'] ?? 'IPV4'}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'IPv4 ${account['staticIpServer']['publicIpv4'] ?? '—'}  ·  IPv6 ${account['staticIpServer']['publicIpv6'] ?? '—'}',
                    style: const TextStyle(fontSize: 10),
                  ),
                ],
              )),
              Text(
                (account['staticIpServer']['routeStatus'] ?? 'NOT_CONFIGURED').toString().replaceAll('_', ' '),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
              ),
            ]),
          ),
        ],
        const Divider(height: 24),
        Row(children: [
          Expanded(child: _detail('AUTH STATUS', (account['authStatus'] ?? 'PENDING').toString())),
          Expanded(child: _detail('CONNECTION', (account['connectionStatus'] ?? 'DISCONNECTED').toString())),
          Expanded(child: _detail('BROKER', (broker['code'] ?? 'ANGELONE').toString())),
        ]),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _updateSavedCredentials(account),
              icon: const Icon(Icons.key_rounded, size: 16),
              label: const Text('Update saved credentials'),
            ),
            if (connected)
              OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 17), label: const Text('Refresh status')),
            FilledButton.icon(
              onPressed: () => _connect(account),
              icon: const Icon(Icons.lock_open, size: 17),
              label: Text(connected ? 'Reconnect' : 'Login to Angel One'),
            ),
          ],
        ),
      ])),
    );
  }

  Widget _detail(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(fontSize: 9, letterSpacing: .8, color: Theme.of(context).hintColor, fontWeight: FontWeight.w700)),
    const SizedBox(height: 4),
    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
  ]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Broker Connections'), actions: [
        IconButton(onPressed: loading ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh accounts'),
        const SizedBox(width: 8),
      ]),
      floatingActionButton: MediaQuery.sizeOf(context).width <= 560 ? FloatingActionButton.extended(onPressed: _createAccount, icon: const Icon(Icons.add), label: const Text('Add account')) : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 600 ? 14 : 24, vertical: 18),
          children: [
            _hero(context),
            const SizedBox(height: 22),
            Row(children: [
              const Expanded(child: Text('Your accounts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              Text('${accounts.length} total', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
            ]),
            const SizedBox(height: 12),
            if (loading) const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator()))
            else if (error != null) Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
              const Icon(Icons.cloud_off_outlined, size: 34, color: Colors.orange),
              const SizedBox(height: 8),
              Text(error!, textAlign: TextAlign.center),
              TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
            ])))
            else if (accounts.isEmpty) Card(
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: Theme.of(context).dividerColor)),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30), child: Column(children: [
                Icon(Icons.account_balance_wallet_outlined, size: 42, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                const Text('No broker account connected', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 6),
                Text('Add your Angel One account, then authenticate with your current TOTP to enable live quotes and broker activity.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: _createAccount, icon: const Icon(Icons.add), label: const Text('Add Angel One account')),
              ])),
            )
            else ...accounts.whereType<Map>().map((a) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _accountCard(Map<String, dynamic>.from(a)))),
            const SizedBox(height: 10),
            Card(elevation: 0, color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Padding(padding: EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, size: 18),
              SizedBox(width: 10),
              Expanded(child: Text('Security note: NexTrade encrypts broker credentials at rest. TOTP is used only during login. Never share your PIN, API key or authenticator code with anyone.', style: TextStyle(fontSize: 11))),
            ]))),
          ],
        ),
      ),
    );
  }
}
).hasMatch(part)) return false;
      final octet = int.tryParse(part);
      if (octet == null || octet < 0 || octet > 255) return false;
    }
    return true;
  }

  bool _isValidIpv6(String value) {
    final ip = value.trim();
    if (ip.isEmpty || !ip.contains(':') ||
        !RegExp(r'^[0-9a-fA-F:]+
    if (e is DioException) {
      final body = e.response?.data;
      if (body is Map && body['error'] is Map) return body['error']['message']?.toString() ?? e.message ?? 'Request failed';
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final values = await Future.wait([_service.getBrokerAccounts(), _service.getBrokers()]);
      if (!mounted) return;
      setState(() {
        accounts = (_data(values[0]) as List?) ?? [];
        brokers = ((_data(values[1]) as List?) ?? []).where((b) => b is Map && b['code'] == 'ANGELONE').toList();
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { error = _message(e); loading = false; });
    }
  }

  Future<void> _createAccount() async {
    if (brokers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Angel One is not enabled in broker settings.')));
      return;
    }
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController();
    final client = TextEditingController();
    final apiKey = TextEditingController();
    final pin = TextEditingController();
    final staticIp = TextEditingController();
    String? brokerId = brokers.first['id']?.toString();
    bool saving = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Add Angel One account'),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: brokerId,
              decoration: const InputDecoration(labelText: 'Broker'),
              items: brokers.map((b) => DropdownMenuItem<String>(value: b['id'].toString(), child: Text((b['displayName'] ?? b['name'] ?? b['code']).toString()))).toList(),
              onChanged: (v) => setDialogState(() => brokerId = v),
            ),
            const SizedBox(height: 10),
            TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Account display name', prefixIcon: Icon(Icons.badge_outlined)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter an account name' : null),
            const SizedBox(height: 10),
            TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Angel One client ID', prefixIcon: Icon(Icons.person_outline)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Client ID is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: apiKey, decoration: const InputDecoration(labelText: 'SmartAPI key', prefixIcon: Icon(Icons.key_outlined)), validator: (v) => (v == null || v.trim().isEmpty) ? 'API key is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: pin, obscureText: true, decoration: const InputDecoration(labelText: 'Trading PIN', prefixIcon: Icon(Icons.lock_outline)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Trading PIN is required' : null),
            const SizedBox(height: 10),
            TextFormField(
              controller: staticIp,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Registered Static Public IP *',
                hintText: 'IPv4 or IPv6 address',
                prefixIcon: Icon(Icons.language_outlined),
                helperText: 'Must match a public IP registered with Angel One SmartAPI.',
              ),
              validator: (value) {
                final ip = (value ?? '').trim();
                final parsed = InternetAddress.tryParse(ip);
                if (parsed == null) return 'Enter a valid IPv4 or IPv6 address';
                if (parsed.type == InternetAddressType.IPv4) {
                  final octets = ip.split('.').map(int.tryParse).toList();
                  if (octets.any((octet) => octet == null || octet < 0 || octet > 255)) {
                    return 'Enter a valid IPv4 address';
                  }
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.shield_outlined, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('Credentials are encrypted before storage. Your TOTP is requested only during connection and is not saved.', style: TextStyle(fontSize: 12))),
              ]),
            ),
          ]),
        ))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: saving ? null : () async {
              if (!formKey.currentState!.validate() || brokerId == null) return;
              setDialogState(() => saving = true);
              try {
                await _service.createBrokerAccount({
                  'brokerId': brokerId, 'accountName': name.text.trim(),
                  'clientId': client.text.trim(), 'apiKey': apiKey.text.trim(),
                  'pin': pin.text, 'staticIp': staticIp.text.trim(),
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                await _load();
              } catch (e) {
                setDialogState(() => saving = false);
                if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
              }
            },
            icon: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
            label: Text(saving ? 'Saving…' : 'Save account'),
          ),
        ],
      ),
    ));
    name.dispose(); client.dispose(); apiKey.dispose(); pin.dispose(); staticIp.dispose();
  }

  Future<void> _editAccount(Map<String, dynamic> account) async {
    final name = TextEditingController(text: account['accountName']?.toString() ?? '');
    final client = TextEditingController(text: account['clientId']?.toString() ?? '');
    final staticIp = TextEditingController(text: account['staticIp']?.toString() ?? '');
    final key = GlobalKey<FormState>();
    bool saving = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Edit broker account'),
        content: SizedBox(width: 440, child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Account name'), validator: (v) => v == null || v.trim().isEmpty ? 'Account name is required' : null),
          const SizedBox(height: 10),
          TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Client ID'), validator: (v) => v == null || v.trim().isEmpty ? 'Client ID is required' : null),
          const SizedBox(height: 10),
          TextFormField(controller: staticIp, decoration: const InputDecoration(labelText: 'Registered static IP')),
        ]))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: saving ? null : () async {
            if (!key.currentState!.validate()) return;
            setDialogState(() => saving = true);
            try {
              await _service.updateBrokerAccount(account['id'].toString(), {'accountName': name.text.trim(), 'clientId': client.text.trim(), 'staticIp': staticIp.text.trim().isEmpty ? null : staticIp.text.trim()});
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              await _load();
            } catch (e) {
              setDialogState(() => saving = false);
              if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
            }
          }, child: Text(saving ? 'Saving…' : 'Save changes')),
        ],
      ),
    ));
    name.dispose(); client.dispose(); staticIp.dispose();
  }

  Future<void> _deleteAccount(Map<String, dynamic> account) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Remove broker account?'),
      content: Text('Remove "${account['accountName'] ?? account['clientId'] ?? 'this account'}" from NexTrade? This disables the account in this tenant; it does not close broker positions.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: Colors.red), child: const Text('Remove account')),
      ],
    ));
    if (confirmed != true) return;
    try { await _service.deleteBrokerAccount(account['id'].toString()); await _load(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
  }
  Future<void> _updateSavedCredentials(Map<String, dynamic> account) async {
    final apiKey = TextEditingController();
    final pin = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Update saved broker credentials'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                  controller: apiKey,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New SmartAPI key', prefixIcon: Icon(Icons.key_outlined)),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the API key to replace the saved key' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'New trading PIN', prefixIcon: Icon(Icons.lock_outline)),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the trading PIN to replace the saved PIN' : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Credentials are encrypted and saved to this broker account. They are not displayed again. Your current TOTP is requested separately whenever you connect.',
                  style: TextStyle(fontSize: 11, height: 1.4),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: saving ? null : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => saving = true);
                try {
                  await _service.updateBrokerAccount(account['id'].toString(), {
                    'apiKey': apiKey.text.trim(),
                    'apiSecret': pin.text,
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Broker credentials encrypted and saved')));
                    await _load();
                  }
                } catch (e) {
                  setDialogState(() => saving = false);
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
                  }
                }
              },
              child: Text(saving ? 'Saving…' : 'Save credentials'),
            ),
          ],
        ),
      ),
    );
    apiKey.dispose();
    pin.dispose();
  }

  Future<void> _connect(Map account) async {
    final totp = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool connecting = false;
    String? loginError;
    final connected = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Connect Angel One'),
          content: SizedBox(
            width: 380,
            child: Form(
              key: formKey,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((account['accountName'] ?? 'Angel One account').toString(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Client ID · ${account['clientId'] ?? '—'}',
                  style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
                const SizedBox(height: 18),
                TextFormField(
                  controller: totp,
                  autofocus: true,
                  enabled: !connecting,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  decoration: const InputDecoration(
                    labelText: '6-digit authenticator code',
                    hintText: '000000',
                    counterText: '',
                  ),
                  validator: (value) => value == null || !RegExp(r'^\d{6}$').hasMatch(value.trim())
                    ? 'Enter the current 6-digit TOTP code' : null,
                ),
                if (loginError != null) ...[
                  const SizedBox(height: 10),
                  Text(loginError!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11)),
                ],
                const SizedBox(height: 4),
                Text('Your TOTP is used only for this login and is not saved.',
                  style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: connecting ? null : () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: connecting ? null : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() { connecting = true; loginError = null; });
                try {
                  await _service.connectBrokerAccountWithTotp(account['id'].toString(), totp.text.trim());
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (error) {
                  setDialogState(() { connecting = false; loginError = _message(error); });
                }
              },
              child: connecting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
    totp.dispose();
    if (connected == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Angel One connected successfully')),
      );
      await _load();
    }
  }

  Widget _statusChip(bool connected) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: (connected ? Colors.green : Colors.orange).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: (connected ? Colors.green : Colors.orange).withValues(alpha: .35)),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(connected ? Icons.check_circle : Icons.circle_outlined, size: 14, color: connected ? Colors.green : Colors.orange),
      const SizedBox(width: 6),
      Text(connected ? 'Connected' : 'Not connected', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: connected ? Colors.green : Colors.orange)),
    ]),
  );

  Widget _hero(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: cs.primary, width: 3)),
      ),
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: cs.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(7)), child: Icon(Icons.account_balance, color: cs.primary, size: 22)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Broker connections', style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('Manage account credentials, daily authentication and connection status.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11)),
        ])),
        const SizedBox(width: 10),
        if (MediaQuery.sizeOf(context).width > 560)
          FilledButton.icon(onPressed: _createAccount, icon: const Icon(Icons.add, size: 16), label: const Text('Add account')),
      ]),
    );
  }

  bool _isConnectedToday(Map<String, dynamic> account) {
    if (account['authStatus'] != 'AUTHENTICATED' || account['connectionStatus'] != 'CONNECTED' || account['accountStatus'] != 'ACTIVE') return false;
    final lastLogin = DateTime.tryParse(account['lastLoginAt']?.toString() ?? '')?.toLocal();
    if (lastLogin == null) return false;
    final now = DateTime.now();
    return lastLogin.year == now.year && lastLogin.month == now.month && lastLogin.day == now.day;
  }

  Widget _accountCard(Map<String, dynamic> account) {
    final broker = account['broker'] is Map ? account['broker'] as Map : {};
    final connected = _isConnectedToday(account);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .6))),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)), child: Icon(Icons.show_chart, color: Theme.of(context).colorScheme.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((account['accountName'] ?? 'Broker account').toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 3),
            Text('${broker['displayName'] ?? broker['name'] ?? 'Angel One'}  ·  ${account['clientId'] ?? 'Client ID unavailable'}', style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
          ])),
          _statusChip(connected),
          PopupMenuButton<String>(
            tooltip: 'Account actions',
            onSelected: (action) {
              if (action == 'edit') _editAccount(account);
              if (action == 'credentials') _updateSavedCredentials(account);
              if (action == 'delete') _deleteAccount(account);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit account details')),
              PopupMenuItem(value: 'credentials', child: Text('Update credentials')),
              PopupMenuItem(value: 'delete', child: Text('Remove account')),
            ],
          ),
        ]),
        if (account['staticIpServer'] is Map) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              const Icon(Icons.router_outlined, size: 17),
              const SizedBox(width: 8),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Assigned static IP · ${account['staticIpServer']['ipFamily'] ?? 'IPV4'}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'IPv4 ${account['staticIpServer']['publicIpv4'] ?? '—'}  ·  IPv6 ${account['staticIpServer']['publicIpv6'] ?? '—'}',
                    style: const TextStyle(fontSize: 10),
                  ),
                ],
              )),
              Text(
                (account['staticIpServer']['routeStatus'] ?? 'NOT_CONFIGURED').toString().replaceAll('_', ' '),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
              ),
            ]),
          ),
        ],
        const Divider(height: 24),
        Row(children: [
          Expanded(child: _detail('AUTH STATUS', (account['authStatus'] ?? 'PENDING').toString())),
          Expanded(child: _detail('CONNECTION', (account['connectionStatus'] ?? 'DISCONNECTED').toString())),
          Expanded(child: _detail('BROKER', (broker['code'] ?? 'ANGELONE').toString())),
        ]),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _updateSavedCredentials(account),
              icon: const Icon(Icons.key_rounded, size: 16),
              label: const Text('Update saved credentials'),
            ),
            if (connected)
              OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 17), label: const Text('Refresh status')),
            FilledButton.icon(
              onPressed: () => _connect(account),
              icon: const Icon(Icons.lock_open, size: 17),
              label: Text(connected ? 'Reconnect' : 'Login to Angel One'),
            ),
          ],
        ),
      ])),
    );
  }

  Widget _detail(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(fontSize: 9, letterSpacing: .8, color: Theme.of(context).hintColor, fontWeight: FontWeight.w700)),
    const SizedBox(height: 4),
    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
  ]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Broker Connections'), actions: [
        IconButton(onPressed: loading ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh accounts'),
        const SizedBox(width: 8),
      ]),
      floatingActionButton: MediaQuery.sizeOf(context).width <= 560 ? FloatingActionButton.extended(onPressed: _createAccount, icon: const Icon(Icons.add), label: const Text('Add account')) : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 600 ? 14 : 24, vertical: 18),
          children: [
            _hero(context),
            const SizedBox(height: 22),
            Row(children: [
              const Expanded(child: Text('Your accounts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              Text('${accounts.length} total', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
            ]),
            const SizedBox(height: 12),
            if (loading) const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator()))
            else if (error != null) Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
              const Icon(Icons.cloud_off_outlined, size: 34, color: Colors.orange),
              const SizedBox(height: 8),
              Text(error!, textAlign: TextAlign.center),
              TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
            ])))
            else if (accounts.isEmpty) Card(
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: Theme.of(context).dividerColor)),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30), child: Column(children: [
                Icon(Icons.account_balance_wallet_outlined, size: 42, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                const Text('No broker account connected', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 6),
                Text('Add your Angel One account, then authenticate with your current TOTP to enable live quotes and broker activity.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: _createAccount, icon: const Icon(Icons.add), label: const Text('Add Angel One account')),
              ])),
            )
            else ...accounts.whereType<Map>().map((a) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _accountCard(Map<String, dynamic>.from(a)))),
            const SizedBox(height: 10),
            Card(elevation: 0, color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Padding(padding: EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, size: 18),
              SizedBox(width: 10),
              Expanded(child: Text('Security note: NexTrade encrypts broker credentials at rest. TOTP is used only during login. Never share your PIN, API key or authenticator code with anyone.', style: TextStyle(fontSize: 11))),
            ]))),
          ],
        ),
      ),
    );
  }
}
).hasMatch(ip)) return false;
    if (ip.split('::').length > 2) return false;

    final compressed = ip.contains('::');
    if (!compressed && (ip.startsWith(':') || ip.endsWith(':'))) return false;
    final groups = ip.split(':').where((part) => part.isNotEmpty).toList();
    if (groups.any((part) => part.length > 4)) return false;
    return compressed ? groups.length < 8 : groups.length == 8;
  }

  bool _isValidIpAddress(String value) =>
      _isValidIpv4(value.trim()) || _isValidIpv6(value.trim());

  String _message(Object e) {
    if (e is DioException) {
      final body = e.response?.data;
      if (body is Map && body['error'] is Map) return body['error']['message']?.toString() ?? e.message ?? 'Request failed';
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final values = await Future.wait([_service.getBrokerAccounts(), _service.getBrokers()]);
      if (!mounted) return;
      setState(() {
        accounts = (_data(values[0]) as List?) ?? [];
        brokers = ((_data(values[1]) as List?) ?? []).where((b) => b is Map && b['code'] == 'ANGELONE').toList();
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { error = _message(e); loading = false; });
    }
  }

  Future<void> _createAccount() async {
    if (brokers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Angel One is not enabled in broker settings.')));
      return;
    }
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController();
    final client = TextEditingController();
    final apiKey = TextEditingController();
    final pin = TextEditingController();
    final staticIp = TextEditingController();
    String? brokerId = brokers.first['id']?.toString();
    bool saving = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Add Angel One account'),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: brokerId,
              decoration: const InputDecoration(labelText: 'Broker'),
              items: brokers.map((b) => DropdownMenuItem<String>(value: b['id'].toString(), child: Text((b['displayName'] ?? b['name'] ?? b['code']).toString()))).toList(),
              onChanged: (v) => setDialogState(() => brokerId = v),
            ),
            const SizedBox(height: 10),
            TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Account display name', prefixIcon: Icon(Icons.badge_outlined)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter an account name' : null),
            const SizedBox(height: 10),
            TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Angel One client ID', prefixIcon: Icon(Icons.person_outline)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Client ID is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: apiKey, decoration: const InputDecoration(labelText: 'SmartAPI key', prefixIcon: Icon(Icons.key_outlined)), validator: (v) => (v == null || v.trim().isEmpty) ? 'API key is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: pin, obscureText: true, decoration: const InputDecoration(labelText: 'Trading PIN', prefixIcon: Icon(Icons.lock_outline)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Trading PIN is required' : null),
            const SizedBox(height: 10),
            TextFormField(
              controller: staticIp,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Registered Static Public IP *',
                hintText: 'IPv4 or IPv6 address',
                prefixIcon: Icon(Icons.language_outlined),
                helperText: 'Must match a public IP registered with Angel One SmartAPI.',
              ),
              validator: (value) {
                final ip = (value ?? '').trim();
                final parsed = InternetAddress.tryParse(ip);
                if (parsed == null) return 'Enter a valid IPv4 or IPv6 address';
                if (parsed.type == InternetAddressType.IPv4) {
                  final octets = ip.split('.').map(int.tryParse).toList();
                  if (octets.any((octet) => octet == null || octet < 0 || octet > 255)) {
                    return 'Enter a valid IPv4 address';
                  }
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.shield_outlined, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('Credentials are encrypted before storage. Your TOTP is requested only during connection and is not saved.', style: TextStyle(fontSize: 12))),
              ]),
            ),
          ]),
        ))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: saving ? null : () async {
              if (!formKey.currentState!.validate() || brokerId == null) return;
              setDialogState(() => saving = true);
              try {
                await _service.createBrokerAccount({
                  'brokerId': brokerId, 'accountName': name.text.trim(),
                  'clientId': client.text.trim(), 'apiKey': apiKey.text.trim(),
                  'pin': pin.text, 'staticIp': staticIp.text.trim(),
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                await _load();
              } catch (e) {
                setDialogState(() => saving = false);
                if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
              }
            },
            icon: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
            label: Text(saving ? 'Saving…' : 'Save account'),
          ),
        ],
      ),
    ));
    name.dispose(); client.dispose(); apiKey.dispose(); pin.dispose(); staticIp.dispose();
  }

  Future<void> _editAccount(Map<String, dynamic> account) async {
    final name = TextEditingController(text: account['accountName']?.toString() ?? '');
    final client = TextEditingController(text: account['clientId']?.toString() ?? '');
    final staticIp = TextEditingController(text: account['staticIp']?.toString() ?? '');
    final key = GlobalKey<FormState>();
    bool saving = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Edit broker account'),
        content: SizedBox(width: 440, child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Account name'), validator: (v) => v == null || v.trim().isEmpty ? 'Account name is required' : null),
          const SizedBox(height: 10),
          TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Client ID'), validator: (v) => v == null || v.trim().isEmpty ? 'Client ID is required' : null),
          const SizedBox(height: 10),
          TextFormField(controller: staticIp, decoration: const InputDecoration(labelText: 'Registered static IP')),
        ]))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: saving ? null : () async {
            if (!key.currentState!.validate()) return;
            setDialogState(() => saving = true);
            try {
              await _service.updateBrokerAccount(account['id'].toString(), {'accountName': name.text.trim(), 'clientId': client.text.trim(), 'staticIp': staticIp.text.trim().isEmpty ? null : staticIp.text.trim()});
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              await _load();
            } catch (e) {
              setDialogState(() => saving = false);
              if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
            }
          }, child: Text(saving ? 'Saving…' : 'Save changes')),
        ],
      ),
    ));
    name.dispose(); client.dispose(); staticIp.dispose();
  }

  Future<void> _deleteAccount(Map<String, dynamic> account) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Remove broker account?'),
      content: Text('Remove "${account['accountName'] ?? account['clientId'] ?? 'this account'}" from NexTrade? This disables the account in this tenant; it does not close broker positions.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: Colors.red), child: const Text('Remove account')),
      ],
    ));
    if (confirmed != true) return;
    try { await _service.deleteBrokerAccount(account['id'].toString()); await _load(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
  }
  Future<void> _updateSavedCredentials(Map<String, dynamic> account) async {
    final apiKey = TextEditingController();
    final pin = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Update saved broker credentials'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                  controller: apiKey,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New SmartAPI key', prefixIcon: Icon(Icons.key_outlined)),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the API key to replace the saved key' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'New trading PIN', prefixIcon: Icon(Icons.lock_outline)),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter the trading PIN to replace the saved PIN' : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Credentials are encrypted and saved to this broker account. They are not displayed again. Your current TOTP is requested separately whenever you connect.',
                  style: TextStyle(fontSize: 11, height: 1.4),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: saving ? null : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => saving = true);
                try {
                  await _service.updateBrokerAccount(account['id'].toString(), {
                    'apiKey': apiKey.text.trim(),
                    'apiSecret': pin.text,
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Broker credentials encrypted and saved')));
                    await _load();
                  }
                } catch (e) {
                  setDialogState(() => saving = false);
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
                  }
                }
              },
              child: Text(saving ? 'Saving…' : 'Save credentials'),
            ),
          ],
        ),
      ),
    );
    apiKey.dispose();
    pin.dispose();
  }

  Future<void> _connect(Map account) async {
    final totp = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool connecting = false;
    String? loginError;
    final connected = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Connect Angel One'),
          content: SizedBox(
            width: 380,
            child: Form(
              key: formKey,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((account['accountName'] ?? 'Angel One account').toString(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Client ID · ${account['clientId'] ?? '—'}',
                  style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
                const SizedBox(height: 18),
                TextFormField(
                  controller: totp,
                  autofocus: true,
                  enabled: !connecting,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  decoration: const InputDecoration(
                    labelText: '6-digit authenticator code',
                    hintText: '000000',
                    counterText: '',
                  ),
                  validator: (value) => value == null || !RegExp(r'^\d{6}$').hasMatch(value.trim())
                    ? 'Enter the current 6-digit TOTP code' : null,
                ),
                if (loginError != null) ...[
                  const SizedBox(height: 10),
                  Text(loginError!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11)),
                ],
                const SizedBox(height: 4),
                Text('Your TOTP is used only for this login and is not saved.',
                  style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: connecting ? null : () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: connecting ? null : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() { connecting = true; loginError = null; });
                try {
                  await _service.connectBrokerAccountWithTotp(account['id'].toString(), totp.text.trim());
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (error) {
                  setDialogState(() { connecting = false; loginError = _message(error); });
                }
              },
              child: connecting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
    totp.dispose();
    if (connected == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Angel One connected successfully')),
      );
      await _load();
    }
  }

  Widget _statusChip(bool connected) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: (connected ? Colors.green : Colors.orange).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: (connected ? Colors.green : Colors.orange).withValues(alpha: .35)),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(connected ? Icons.check_circle : Icons.circle_outlined, size: 14, color: connected ? Colors.green : Colors.orange),
      const SizedBox(width: 6),
      Text(connected ? 'Connected' : 'Not connected', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: connected ? Colors.green : Colors.orange)),
    ]),
  );

  Widget _hero(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: cs.primary, width: 3)),
      ),
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: cs.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(7)), child: Icon(Icons.account_balance, color: cs.primary, size: 22)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Broker connections', style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('Manage account credentials, daily authentication and connection status.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11)),
        ])),
        const SizedBox(width: 10),
        if (MediaQuery.sizeOf(context).width > 560)
          FilledButton.icon(onPressed: _createAccount, icon: const Icon(Icons.add, size: 16), label: const Text('Add account')),
      ]),
    );
  }

  bool _isConnectedToday(Map<String, dynamic> account) {
    if (account['authStatus'] != 'AUTHENTICATED' || account['connectionStatus'] != 'CONNECTED' || account['accountStatus'] != 'ACTIVE') return false;
    final lastLogin = DateTime.tryParse(account['lastLoginAt']?.toString() ?? '')?.toLocal();
    if (lastLogin == null) return false;
    final now = DateTime.now();
    return lastLogin.year == now.year && lastLogin.month == now.month && lastLogin.day == now.day;
  }

  Widget _accountCard(Map<String, dynamic> account) {
    final broker = account['broker'] is Map ? account['broker'] as Map : {};
    final connected = _isConnectedToday(account);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .6))),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)), child: Icon(Icons.show_chart, color: Theme.of(context).colorScheme.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((account['accountName'] ?? 'Broker account').toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 3),
            Text('${broker['displayName'] ?? broker['name'] ?? 'Angel One'}  ·  ${account['clientId'] ?? 'Client ID unavailable'}', style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
          ])),
          _statusChip(connected),
          PopupMenuButton<String>(
            tooltip: 'Account actions',
            onSelected: (action) {
              if (action == 'edit') _editAccount(account);
              if (action == 'credentials') _updateSavedCredentials(account);
              if (action == 'delete') _deleteAccount(account);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit account details')),
              PopupMenuItem(value: 'credentials', child: Text('Update credentials')),
              PopupMenuItem(value: 'delete', child: Text('Remove account')),
            ],
          ),
        ]),
        if (account['staticIpServer'] is Map) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              const Icon(Icons.router_outlined, size: 17),
              const SizedBox(width: 8),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Assigned static IP · ${account['staticIpServer']['ipFamily'] ?? 'IPV4'}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'IPv4 ${account['staticIpServer']['publicIpv4'] ?? '—'}  ·  IPv6 ${account['staticIpServer']['publicIpv6'] ?? '—'}',
                    style: const TextStyle(fontSize: 10),
                  ),
                ],
              )),
              Text(
                (account['staticIpServer']['routeStatus'] ?? 'NOT_CONFIGURED').toString().replaceAll('_', ' '),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
              ),
            ]),
          ),
        ],
        const Divider(height: 24),
        Row(children: [
          Expanded(child: _detail('AUTH STATUS', (account['authStatus'] ?? 'PENDING').toString())),
          Expanded(child: _detail('CONNECTION', (account['connectionStatus'] ?? 'DISCONNECTED').toString())),
          Expanded(child: _detail('BROKER', (broker['code'] ?? 'ANGELONE').toString())),
        ]),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _updateSavedCredentials(account),
              icon: const Icon(Icons.key_rounded, size: 16),
              label: const Text('Update saved credentials'),
            ),
            if (connected)
              OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 17), label: const Text('Refresh status')),
            FilledButton.icon(
              onPressed: () => _connect(account),
              icon: const Icon(Icons.lock_open, size: 17),
              label: Text(connected ? 'Reconnect' : 'Login to Angel One'),
            ),
          ],
        ),
      ])),
    );
  }

  Widget _detail(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(fontSize: 9, letterSpacing: .8, color: Theme.of(context).hintColor, fontWeight: FontWeight.w700)),
    const SizedBox(height: 4),
    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
  ]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Broker Connections'), actions: [
        IconButton(onPressed: loading ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh accounts'),
        const SizedBox(width: 8),
      ]),
      floatingActionButton: MediaQuery.sizeOf(context).width <= 560 ? FloatingActionButton.extended(onPressed: _createAccount, icon: const Icon(Icons.add), label: const Text('Add account')) : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 600 ? 14 : 24, vertical: 18),
          children: [
            _hero(context),
            const SizedBox(height: 22),
            Row(children: [
              const Expanded(child: Text('Your accounts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              Text('${accounts.length} total', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
            ]),
            const SizedBox(height: 12),
            if (loading) const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator()))
            else if (error != null) Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
              const Icon(Icons.cloud_off_outlined, size: 34, color: Colors.orange),
              const SizedBox(height: 8),
              Text(error!, textAlign: TextAlign.center),
              TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
            ])))
            else if (accounts.isEmpty) Card(
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: Theme.of(context).dividerColor)),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30), child: Column(children: [
                Icon(Icons.account_balance_wallet_outlined, size: 42, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                const Text('No broker account connected', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 6),
                Text('Add your Angel One account, then authenticate with your current TOTP to enable live quotes and broker activity.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: _createAccount, icon: const Icon(Icons.add), label: const Text('Add Angel One account')),
              ])),
            )
            else ...accounts.whereType<Map>().map((a) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _accountCard(Map<String, dynamic>.from(a)))),
            const SizedBox(height: 10),
            Card(elevation: 0, color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Padding(padding: EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, size: 18),
              SizedBox(width: 10),
              Expanded(child: Text('Security note: NexTrade encrypts broker credentials at rest. TOTP is used only during login. Never share your PIN, API key or authenticator code with anyone.', style: TextStyle(fontSize: 11))),
            ]))),
          ],
        ),
      ),
    );
  }
}
