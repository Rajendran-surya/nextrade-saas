import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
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

  dynamic _data(dynamic response) {\n    final raw = response is Response ? response.data : response;\n    return raw is Map && raw.containsKey('data') ? raw['data'] : raw;\n  }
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No enabled brokers are configured.')));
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
        title: const Text('Add broker account'),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: brokerId,
              decoration: const InputDecoration(labelText: 'Broker'),
              items: brokers.map((b) => DropdownMenuItem<String>(
                value: b['id'].toString(),
                child: Text((b['displayName'] ?? b['name'] ?? b['code']).toString()),
              )).toList(),
              onChanged: (v) => setDialogState(() => brokerId = v),
            ),
            TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Account name'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
            TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Angel One client ID'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
            TextFormField(controller: apiKey, decoration: const InputDecoration(labelText: 'SmartAPI key'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
            TextFormField(controller: pin, obscureText: true, decoration: const InputDecoration(labelText: 'Trading PIN'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
            TextFormField(controller: staticIp, decoration: const InputDecoration(labelText: 'Registered static IP (optional)')),
            const SizedBox(height: 8),
            const Text('Credentials are encrypted before storage. Enter your current TOTP only when connecting.', style: TextStyle(fontSize: 11)),
          ]),
        ))),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: saving ? null : () async {
              if (!formKey.currentState!.validate() || brokerId == null) return;
              setDialogState(() => saving = true);
              try {
                await _service.createBrokerAccount({
                  'brokerId': brokerId, 'accountName': name.text.trim(),
                  'clientId': client.text.trim(), 'apiKey': apiKey.text.trim(),
                  'pin': pin.text, 'staticIp': staticIp.text.trim().isEmpty ? null : staticIp.text.trim(),
                });
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                await _load();
              } catch (e) {
                setDialogState(() => saving = false);
                if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
              }
            },
            child: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save account'),
          ),
        ],
      ),
    ));
    name.dispose(); client.dispose(); apiKey.dispose(); pin.dispose(); staticIp.dispose();
  }

  Future<void> _connect(Map account) async {
    final otp = TextEditingController();
    final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Connect Angel One'),
      content: TextField(controller: otp, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Current 6-digit TOTP')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Authenticate')),
      ],
    ));
    if (accepted != true) { otp.dispose(); return; }
    try {
      await _service.connectBrokerAccountWithTotp(account['id'].toString(), otp.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Angel One connected successfully')));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
    } finally { otp.dispose(); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Broker Accounts'), actions: [IconButton(onPressed: loading ? null : _load, icon: const Icon(Icons.refresh))]),
      body: loading ? const Center(child: CircularProgressIndicator())
        : error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!), TextButton(onPressed: _load, child: const Text('Retry'))]))
        : accounts.isEmpty ? const Center(child: Text('No broker accounts added yet.'))
        : ListView.builder(
          itemCount: accounts.length,
          itemBuilder: (_, i) {
            final a = Map<String, dynamic>.from(accounts[i]);
            final broker = a['broker'] is Map ? a['broker'] as Map : {};
            final connected = a['authStatus'] == 'AUTHENTICATED';
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: ListTile(
                title: Text('${a['accountName'] ?? 'Broker account'} · ${a['clientId'] ?? ''}'),
                subtitle: Text('${broker['displayName'] ?? broker['name'] ?? broker['code'] ?? ''} · ${a['authStatus'] ?? 'PENDING'} · ${a['connectionStatus'] ?? 'DISCONNECTED'}'),
                trailing: connected ? const Icon(Icons.check_circle, color: Colors.green) : FilledButton(onPressed: () => _connect(a), child: const Text('Connect')),
              ),
            );
          },
        ),
      floatingActionButton: FloatingActionButton.extended(onPressed: _createAccount, icon: const Icon(Icons.add), label: const Text('Add account')),
    );
  }
}
