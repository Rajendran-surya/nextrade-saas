import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';

class ExternalIpConfigurationPage extends StatefulWidget {
  const ExternalIpConfigurationPage({super.key});

  @override
  State<ExternalIpConfigurationPage> createState() => _ExternalIpConfigurationPageState();
}

class _ExternalIpConfigurationPageState extends State<ExternalIpConfigurationPage> {
  List<Map<String, dynamic>> _servers = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final response = await ApiClient.instance.get('/api/v1/static-ip/servers');
      final root = response.data;
      final data = root is Map && root['data'] is List ? root['data'] as List : root is List ? root : <dynamic>[];
      final rows = data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).where((e) => e['provider']?.toString().toUpperCase() != 'E2E_NETWORKS').toList();
      if (!mounted) return;
      setState(() { _servers = rows; _loading = false; });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() { _error = _message(e); _loading = false; });
    }
  }

  String _message(DioException e) {
    final body = e.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return e.message ?? 'Unable to load external IP configurations.';
  }

  bool _validIpv4(String value) {
    final parts = value.trim().split('.');
    if (parts.length != 4) return false;
    final octets = parts.map(int.tryParse).toList();
    return octets.every((v) => v != null && v >= 0 && v <= 255);
  }

  Future<void> _addExternalIp() async {
    final provider = TextEditingController();
    final ip = TextEditingController();
    final reference = TextEditingController();
    final notes = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Register purchased static IPv4'),
        content: SizedBox(width: 480, child: Form(
          key: formKey,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: provider, decoration: const InputDecoration(labelText: 'IP provider', hintText: 'Provider / vendor name'), validator: (v) => v == null || v.trim().isEmpty ? 'Provider is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: ip, decoration: const InputDecoration(labelText: 'Purchased public IPv4', hintText: '203.0.113.10'), keyboardType: TextInputType.number, validator: (v) => v == null || !_validIpv4(v) ? 'Enter a valid IPv4 address' : null),
            const SizedBox(height: 10),
            TextFormField(controller: reference, decoration: const InputDecoration(labelText: 'Provider service / order reference')),
            const SizedBox(height: 10),
            TextFormField(controller: notes, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notes', hintText: 'Optional provider details')),
            const SizedBox(height: 12),
            const Text('Registering an address does not route broker traffic through it. A real gateway/tunnel must be configured and verified separately before broker use.', style: TextStyle(fontSize: 11)),
          ])),
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true); }, child: const Text('Save IP')),
        ],
      )),
    );
    if (submitted == true) {
      setState(() => _saving = true);
      try {
        await ApiClient.instance.post('/api/v1/static-ip/external', data: {
          'provider': provider.text.trim(),
          'publicIpv4': ip.text.trim(),
          'serviceReference': reference.text.trim(),
          'notes': notes.text.trim(),
        });
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('External IP registered. Gateway routing is still not configured.')));
        await _load();
      } on DioException catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    provider.dispose();
    ip.dispose();
    reference.dispose();
    notes.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('External IP Configuration', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text('Register and review static IPv4 addresses purchased directly from your provider.', style: theme.textTheme.bodySmall),
            ])),
            IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh)),
            const SizedBox(width: 6),
            FilledButton.icon(onPressed: _saving ? null : _addExternalIp, icon: const Icon(Icons.add), label: const Text('Add external IP')),
          ]),
          const SizedBox(height: 18),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.info_outline, color: Colors.amber),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Routing is not enabled by registering an IP', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('The purchased IPv4 is recorded here for account configuration. NexTrade will not claim it is active for broker API traffic until a real external gateway or VPN route is installed and its outbound IP is verified.', style: theme.textTheme.bodySmall),
            ])),
          ]))),
          const SizedBox(height: 16),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator())),
          if (_error != null) Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)))),
          if (!_loading && _error == null && _servers.isEmpty)
            Card(child: Padding(padding: const EdgeInsets.all(28), child: Column(children: [
              const Icon(Icons.router_outlined, size: 36),
              const SizedBox(height: 10),
              const Text('No external IP addresses registered', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text('Use Add external IP after purchasing a public IPv4 address from your provider.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
            ]))),
          for (final server in _servers) _serverCard(theme, server),
        ],
      ),
    );
  }

  Widget _serverCard(ThemeData theme, Map<String, dynamic> server) {
    final account = server['assignedBrokerAccount'] is Map ? Map<String, dynamic>.from(server['assignedBrokerAccount'] as Map) : null;
    final route = server['routeStatus']?.toString() ?? 'NOT_CONFIGURED';
    final gateway = server['gatewayStatus']?.toString() ?? 'NOT_CONFIGURED';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(server['provider']?.toString() ?? 'External provider', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          _statusChip(server['status']?.toString() ?? 'PROVISIONED'),
        ]),
        const SizedBox(height: 12),
        SelectableText(server['publicIpv4']?.toString() ?? 'IPv4 not registered', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 17)),
        if ((server['externalOrderRef'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Service reference: ${server['externalOrderRef']}', style: theme.textTheme.bodySmall)),
        if (account != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Assigned account: ${account['accountName'] ?? account['clientId'] ?? account['id']}', style: theme.textTheme.bodySmall)),
        const Divider(height: 24),
        _stateRow('Gateway', gateway, theme),
        _stateRow('Broker egress route', route, theme),
        _stateRow('IP verification', server['ipVerifiedAt'] == null ? 'NOT VERIFIED' : 'PROVIDER IP VERIFIED', theme),
        const SizedBox(height: 8),
        Text('Broker assignment remains blocked until gateway and route status are both READY. Registering the IP alone does not change server egress.', style: theme.textTheme.bodySmall),
      ])),
    );
  }

  Widget _statusChip(String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: Colors.blue.withOpacity(.10), borderRadius: BorderRadius.circular(20)),
    child: Text(value.replaceAll('_', ' '), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
  );

  Widget _stateRow(String label, String value, ThemeData theme) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(children: [
      Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
      Text(value.replaceAll('_', ' '), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );
}
