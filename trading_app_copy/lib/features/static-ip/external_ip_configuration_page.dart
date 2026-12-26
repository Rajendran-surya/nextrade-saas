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
  List<Map<String, dynamic>> _accounts = [];
  bool _loading = true;
  bool _saving = false;
  String? _verifyingId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  dynamic _unwrap(dynamic root) {
    if (root is Map && root['data'] != null) return root['data'];
    return root;
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final responses = await Future.wait([
        ApiClient.instance.get('/api/v1/static-ip/servers'),
        ApiClient.instance.get('/api/v1/broker-accounts'),
      ]);
      final serverData = _unwrap(responses[0].data);
      final accountData = _unwrap(responses[1].data);
      final servers = serverData is List
          ? serverData.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).where((e) => e['provider']?.toString().toUpperCase() != 'E2E_NETWORKS').toList()
          : <Map<String, dynamic>>[];
      final accounts = accountData is List
          ? accountData.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() { _servers = servers; _accounts = accounts; _loading = false; });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() { _error = _message(e); _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = 'Unable to load external IP records: $e'; _loading = false; });
    }
  }

  String _message(DioException e) {
    final body = e.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return e.message ?? 'Request failed.';
  }

  bool _validIpv4(String value) {
    final parts = value.trim().split('.');
    if (parts.length != 4) return false;
    final octets = parts.map(int.tryParse).toList();
    return octets.every((v) => v != null && v >= 0 && v <= 255);
  }

  bool _validIpv6(String value) {
    final ip = value.trim();
    if (!ip.contains(':') || !RegExp(r'^[0-9a-fA-F:.]+

  Future<void> _addExternalIp() async {
    final family = ValueNotifier<String>('IPV6');
    final ipv4 = TextEditingController();
    final ipv6 = TextEditingController();
    final proxyHost = TextEditingController(text: 'ipv6-mumbai.trueip.in');
    final proxyPort = TextEditingController(text: '11603');
    final proxyUsername = TextEditingController();
    final proxyPassword = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Add external static IP'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<String>(
                    value: family.value,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'IP version'),
                    items: const [
                      DropdownMenuItem(value: 'IPV4', child: Text('IPv4')),
                      DropdownMenuItem(value: 'IPV6', child: Text('IPv6')),
                      DropdownMenuItem(value: 'BOTH', child: Text('Both IPv4 + IPv6')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        family.value = value;
                        setDialogState(() {});
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (family.value == 'IPV4' || family.value == 'BOTH')
                    TextFormField(
                      controller: ipv4,
                      decoration: const InputDecoration(labelText: 'Public IPv4 address', hintText: '203.0.113.10'),
                      validator: (value) => (family.value == 'IPV4' || family.value == 'BOTH') && !_validIpv4(value ?? '')
                          ? 'Enter a valid public IPv4 address' : null,
                    ),
                  if (family.value == 'IPV6' || family.value == 'BOTH') ...[
                    TextFormField(
                      controller: ipv6,
                      decoration: const InputDecoration(labelText: 'Public IPv6 address', hintText: '2600:....'),
                      validator: (value) => (family.value == 'IPV6' || family.value == 'BOTH') && !_validIpv6(value ?? '')
                          ? 'Enter a valid public IPv6 address' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: proxyHost,
                      decoration: const InputDecoration(labelText: 'TrueIP proxy host'),
                      validator: (value) => (family.value != 'IPV4' && (value == null || value.trim().isEmpty))
                          ? 'Proxy host is required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: proxyPort,
                      decoration: const InputDecoration(labelText: 'Proxy port'),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (family.value == 'IPV4') return null;
                        final port = int.tryParse(value ?? '');
                        return port == null || port < 1 || port > 65535 ? 'Enter a valid proxy port' : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: proxyUsername,
                      decoration: const InputDecoration(labelText: 'Proxy username'),
                      validator: (value) => family.value != 'IPV4' && (value == null || value.trim().isEmpty)
                          ? 'Proxy username is required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: proxyPassword,
                      decoration: const InputDecoration(labelText: 'Proxy password'),
                      obscureText: true,
                      validator: (value) => family.value != 'IPV4' && (value == null || value.isEmpty)
                          ? 'Proxy password is required' : null,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    family.value == 'IPV4'
                        ? 'IPv4 can be registered here. Live broker routing still requires a verified gateway that exits through this IPv4.'
                        : 'For IPv6, use the egress IPv6 shown in your TrueIP dashboard and whitelist that address in Angel One SmartAPI.',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
              },
              child: const Text('Save IP'),
            ),
          ],
        ),
      ),
    );

    if (submitted == true && mounted) {
      setState(() => _saving = true);
      try {
        final selectedFamily = family.value;
        await ApiClient.instance.post('/api/v1/static-ip/external', data: {
          'provider': selectedFamily == 'IPV4' ? 'External Provider' : 'TrueIP',
          'ipFamily': selectedFamily,
          if (selectedFamily == 'IPV4' || selectedFamily == 'BOTH') 'publicIpv4': ipv4.text.trim(),
          if (selectedFamily == 'IPV6' || selectedFamily == 'BOTH') 'publicIpv6': ipv6.text.trim(),
          if (selectedFamily != 'IPV4') ...{
            'proxyProtocol': 'http',
            'proxyHost': proxyHost.text.trim(),
            'proxyPort': int.parse(proxyPort.text.trim()),
            'proxyUsername': proxyUsername.text.trim(),
            'proxyPassword': proxyPassword.text,
          },
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('External IP registered successfully.')),
          );
        }
        await _load();
      } on DioException catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save IP: ${_message(e)}')),
        );
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save IP: $e')),
        );
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }

    family.dispose();
    ipv4.dispose();
    ipv6.dispose();
    proxyHost.dispose();
    proxyPort.dispose();
    proxyUsername.dispose();
    proxyPassword.dispose();
  }

  Future<void> _assign(Map<String, dynamic> server) async {
    final eligible = _accounts.where((a) => a['staticIpServer'] == null).toList();
    if (eligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No unassigned broker accounts are available. Add a broker account first.')));
      return;
    }
    String? selectedId = eligible.first['id']?.toString();
    bool saving = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Assign external IP to broker account'),
        content: SizedBox(width: 440, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('IPv4: ${server['publicIpv4'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace')),
          if ((server['publicIpv6'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('IPv6: ${server['publicIpv6']}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace'))),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: selectedId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Broker account'),
            items: eligible.map((a) {
              final broker = a['broker'] is Map ? a['broker'] as Map : {};
              final title = '${a['accountName'] ?? a['clientId'] ?? 'Broker account'} · ${broker['displayName'] ?? broker['name'] ?? broker['code'] ?? ''}';
              return DropdownMenuItem(value: a['id'].toString(), child: Text(title, overflow: TextOverflow.ellipsis));
            }).toList(),
            onChanged: saving ? null : (v) => setDialogState(() => selectedId = v),
          ),
          const SizedBox(height: 12),
          const Text('This links the IP to the selected account. It does not activate network routing; login and live broker requests stay blocked until gateway and route verification are READY.', style: TextStyle(fontSize: 11)),
        ])),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: saving || selectedId == null ? null : () async {
              setDialogState(() => saving = true);
              try {
                await ApiClient.instance.post('/api/v1/static-ip/servers/${server['id']}/assign', data: {'brokerAccountId': selectedId});
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } on DioException catch (e) {
                setDialogState(() => saving = false);
                if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
              }
            },
            child: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Assign IP'),
          ),
        ],
      )),
    );
    if (confirmed == true) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('IP assigned to broker account. Routing is still pending verification.')));
      await _load();
    }
  }

  Future<void> _verifyExternal(Map<String,dynamic> server) async {
    final id=server['id']?.toString()??'';
    setState(()=>_verifyingId=id);
    try{
      final response=await ApiClient.instance.post('/api/v1/static-ip/servers/$id/verify-external');
      final data=_unwrap(response.data);
      final observed = data is Map ? data['observedIp']?.toString() ?? 'unknown' : 'unknown';
      final endpointStatus = data is Map ? data['endpointHttpStatus']?.toString() ?? 'unknown' : 'unknown';
      final message = data is Map
          ? data['message']?.toString() ?? 'TrueIP route verified.'
          : 'TrueIP route verified. Exit IP: $observed.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text('$message Exit IP: $observed · Angel One v2 HTTP: $endpointStatus'),
        ));
      }
      await _load();
    }on DioException catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(_message(e))));}
    finally{if(mounted)setState(()=>_verifyingId=null);}
  }

  Future<void> _unassign(Map<String, dynamic> server) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Unassign this IP?'),
      content: const Text('The broker account will no longer be linked to this external IP. Broker API access remains blocked until another valid route is configured.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Unassign')),
      ],
    ));
    if (confirmed != true) return;
    try {
      await ApiClient.instance.delete('/api/v1/static-ip/servers/${server['id']}/assignment');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('External IP unassigned.')));
      await _load();
    } on DioException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
    }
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
              Text('Register IPv4, IPv6 or both addresses, assign them to a broker account, then verify the supported network route.', style: theme.textTheme.bodySmall),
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
              const Text('Assignment and routing are separate steps', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('You can link a registered external IP to one broker account now. NexTrade will not send broker API traffic through it until a real VPN/WireGuard or supported gateway route is installed and its outbound IP is verified.', style: theme.textTheme.bodySmall),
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
              Text('Use Add external IP after purchasing a dedicated address and proxy access from TrueIP.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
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
    final assigned = account != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(server['provider']?.toString() ?? 'External provider', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          _statusChip(assigned ? 'ASSIGNED' : (server['status']?.toString() ?? 'PROVISIONED')),
        ]),
        const SizedBox(height: 12),
        if ((server['publicIpv4'] ?? '').toString().isNotEmpty) SelectableText('IPv4: ${server['publicIpv4']}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 15)),
        if ((server['publicIpv6'] ?? '').toString().isNotEmpty) SelectableText('IPv6: ${server['publicIpv6']}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 15)),
        if ((server['publicIpv4'] ?? '').toString().isEmpty && (server['publicIpv6'] ?? '').toString().isEmpty) const Text('Public IP not registered'),
        if ((server['externalOrderRef'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Service reference: ${server['externalOrderRef']}', style: theme.textTheme.bodySmall)),
        if (account != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Assigned account: ${account['accountName'] ?? account['clientId'] ?? account['id']} · ${(account['broker'] is Map ? account['broker']['name'] : '')}', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700))),
        const Divider(height: 24),
        _stateRow('Gateway', gateway, theme),
        _stateRow('Broker egress route', route, theme),
        _stateRow('IP verification', server['ipVerifiedAt'] == null ? 'NOT VERIFIED' : 'TRUEIP ROUTE VERIFIED', theme),
        const SizedBox(height: 8),
        Text(assigned
            ? 'This IP is linked to the account. Use Verify IP / Test connection to re-check the TrueIP proxy exit address and Angel One v2 network reachability. This does not place a live order or verify broker login.'
            : 'Assign this IP to the broker account that must use it. Then run Verify IP / Test connection to check the saved TrueIP proxy route from the NexTrade backend.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        Wrap(spacing:8,runSpacing:8,children:[
          if (server['provider']?.toString().toUpperCase() != 'E2E_NETWORKS')
            OutlinedButton.icon(
              onPressed: _verifyingId == server['id'] ? null : () => _verifyExternal(server),
              icon: _verifyingId == server['id']
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.network_check, size: 16),
              label: Text(_verifyingId == server['id'] ? 'Testing connection…' : 'Verify IP / Test connection'),
            ),
          if (!assigned)
            FilledButton.icon(onPressed: _saving ? null : () => _assign(server), icon: const Icon(Icons.link, size: 16), label: const Text('Assign to broker account'))
          else
            OutlinedButton.icon(onPressed: _saving ? null : () => _unassign(server), icon: const Icon(Icons.link_off, size: 16), label: const Text('Unassign account')),
        ]),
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
).hasMatch(ip)) return false;
    if (ip.split(':').length < 3 || ip.split('::').length > 2) return false;
    return ip.length <= 45;
  }

  Future<void> _addExternalIp() async {
    final ipv6 = TextEditingController();
    final proxyHost = TextEditingController(text: 'ipv6-mumbai.trueip.in');
    final proxyPort = TextEditingController(text: '11603');
    final proxyUsername = TextEditingController();
    final proxyPassword = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add TrueIP IPv6'),
        content: SizedBox(
          width: 440,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                  controller: ipv6,
                  decoration: const InputDecoration(
                    labelText: 'Public IPv6 address',
                    hintText: '2600:....',
                  ),
                  validator: (value) => value == null ||
                          InternetAddress.tryParse(value.trim())?.type != InternetAddressType.IPv6
                      ? 'Enter your purchased TrueIP IPv6 address'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: proxyHost,
                  decoration: const InputDecoration(labelText: 'Proxy host'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Proxy host is required'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: proxyPort,
                  decoration: const InputDecoration(labelText: 'Proxy port'),
                  keyboardType: TextInputType.number,
                  validator: (value) => value == null ||
                          int.tryParse(value) == null ||
                          int.parse(value) < 1 ||
                          int.parse(value) > 65535
                      ? 'Enter a valid proxy port'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: proxyUsername,
                  decoration: const InputDecoration(labelText: 'Proxy username'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Proxy username is required'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: proxyPassword,
                  decoration: const InputDecoration(labelText: 'Proxy password'),
                  obscureText: true,
                  validator: (value) => value == null || value.isEmpty
                      ? 'Proxy password is required'
                      : null,
                ),
                const SizedBox(height: 12),
                Text(
                  'Use the egress IPv6 shown in your TrueIP dashboard. Whitelist that address in Angel One SmartAPI.',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save IP'),
          ),
        ],
      ),
    );

    if (submitted == true && mounted) {
      setState(() => _saving = true);
      try {
        await ApiClient.instance.post('/api/v1/static-ip/external', data: {
          'provider': 'TrueIP',
          'ipFamily': 'IPV6',
          'publicIpv6': ipv6.text.trim(),
          'proxyProtocol': 'http',
          'proxyHost': proxyHost.text.trim(),
          'proxyPort': int.parse(proxyPort.text.trim()),
          'proxyUsername': proxyUsername.text.trim(),
          'proxyPassword': proxyPassword.text,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('TrueIP IPv6 registered successfully.')),
          );
        }
        await _load();
      } on DioException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save IP: ${_message(e)}')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save IP: $e')),
          );
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }

    ipv6.dispose();
    proxyHost.dispose();
    proxyPort.dispose();
    proxyUsername.dispose();
    proxyPassword.dispose();
  }

  Future<void> _assign(Map<String, dynamic> server) async {
    final eligible = _accounts.where((a) => a['staticIpServer'] == null).toList();
    if (eligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No unassigned broker accounts are available. Add a broker account first.')));
      return;
    }
    String? selectedId = eligible.first['id']?.toString();
    bool saving = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Assign external IP to broker account'),
        content: SizedBox(width: 440, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('IPv4: ${server['publicIpv4'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace')),
          if ((server['publicIpv6'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('IPv6: ${server['publicIpv6']}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace'))),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: selectedId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Broker account'),
            items: eligible.map((a) {
              final broker = a['broker'] is Map ? a['broker'] as Map : {};
              final title = '${a['accountName'] ?? a['clientId'] ?? 'Broker account'} · ${broker['displayName'] ?? broker['name'] ?? broker['code'] ?? ''}';
              return DropdownMenuItem(value: a['id'].toString(), child: Text(title, overflow: TextOverflow.ellipsis));
            }).toList(),
            onChanged: saving ? null : (v) => setDialogState(() => selectedId = v),
          ),
          const SizedBox(height: 12),
          const Text('This links the IP to the selected account. It does not activate network routing; login and live broker requests stay blocked until gateway and route verification are READY.', style: TextStyle(fontSize: 11)),
        ])),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: saving || selectedId == null ? null : () async {
              setDialogState(() => saving = true);
              try {
                await ApiClient.instance.post('/api/v1/static-ip/servers/${server['id']}/assign', data: {'brokerAccountId': selectedId});
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } on DioException catch (e) {
                setDialogState(() => saving = false);
                if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e))));
              }
            },
            child: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Assign IP'),
          ),
        ],
      )),
    );
    if (confirmed == true) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('IP assigned to broker account. Routing is still pending verification.')));
      await _load();
    }
  }

  Future<void> _verifyExternal(Map<String,dynamic> server) async {
    final id=server['id']?.toString()??'';
    setState(()=>_verifyingId=id);
    try{
      final response=await ApiClient.instance.post('/api/v1/static-ip/servers/$id/verify-external');
      final data=_unwrap(response.data);
      final observed = data is Map ? data['observedIp']?.toString() ?? 'unknown' : 'unknown';
      final endpointStatus = data is Map ? data['endpointHttpStatus']?.toString() ?? 'unknown' : 'unknown';
      final message = data is Map
          ? data['message']?.toString() ?? 'TrueIP route verified.'
          : 'TrueIP route verified. Exit IP: $observed.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text('$message Exit IP: $observed · Angel One v2 HTTP: $endpointStatus'),
        ));
      }
      await _load();
    }on DioException catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(_message(e))));}
    finally{if(mounted)setState(()=>_verifyingId=null);}
  }

  Future<void> _unassign(Map<String, dynamic> server) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Unassign this IP?'),
      content: const Text('The broker account will no longer be linked to this external IP. Broker API access remains blocked until another valid route is configured.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Unassign')),
      ],
    ));
    if (confirmed != true) return;
    try {
      await ApiClient.instance.delete('/api/v1/static-ip/servers/${server['id']}/assignment');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('External IP unassigned.')));
      await _load();
    } on DioException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
    }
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
              Text('Register IPv4, IPv6 or both addresses, assign them to a broker account, then verify the supported network route.', style: theme.textTheme.bodySmall),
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
              const Text('Assignment and routing are separate steps', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('You can link a registered external IP to one broker account now. NexTrade will not send broker API traffic through it until a real VPN/WireGuard or supported gateway route is installed and its outbound IP is verified.', style: theme.textTheme.bodySmall),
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
              Text('Use Add external IP after purchasing a dedicated address and proxy access from TrueIP.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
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
    final assigned = account != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(server['provider']?.toString() ?? 'External provider', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          _statusChip(assigned ? 'ASSIGNED' : (server['status']?.toString() ?? 'PROVISIONED')),
        ]),
        const SizedBox(height: 12),
        if ((server['publicIpv4'] ?? '').toString().isNotEmpty) SelectableText('IPv4: ${server['publicIpv4']}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 15)),
        if ((server['publicIpv6'] ?? '').toString().isNotEmpty) SelectableText('IPv6: ${server['publicIpv6']}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 15)),
        if ((server['publicIpv4'] ?? '').toString().isEmpty && (server['publicIpv6'] ?? '').toString().isEmpty) const Text('Public IP not registered'),
        if ((server['externalOrderRef'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Service reference: ${server['externalOrderRef']}', style: theme.textTheme.bodySmall)),
        if (account != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Assigned account: ${account['accountName'] ?? account['clientId'] ?? account['id']} · ${(account['broker'] is Map ? account['broker']['name'] : '')}', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700))),
        const Divider(height: 24),
        _stateRow('Gateway', gateway, theme),
        _stateRow('Broker egress route', route, theme),
        _stateRow('IP verification', server['ipVerifiedAt'] == null ? 'NOT VERIFIED' : 'TRUEIP ROUTE VERIFIED', theme),
        const SizedBox(height: 8),
        Text(assigned
            ? 'This IP is linked to the account. Use Verify IP / Test connection to re-check the TrueIP proxy exit address and Angel One v2 network reachability. This does not place a live order or verify broker login.'
            : 'Assign this IP to the broker account that must use it. Then run Verify IP / Test connection to check the saved TrueIP proxy route from the NexTrade backend.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        Wrap(spacing:8,runSpacing:8,children:[
          if (server['provider']?.toString().toUpperCase() != 'E2E_NETWORKS')
            OutlinedButton.icon(
              onPressed: _verifyingId == server['id'] ? null : () => _verifyExternal(server),
              icon: _verifyingId == server['id']
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.network_check, size: 16),
              label: Text(_verifyingId == server['id'] ? 'Testing connection…' : 'Verify IP / Test connection'),
            ),
          if (!assigned)
            FilledButton.icon(onPressed: _saving ? null : () => _assign(server), icon: const Icon(Icons.link, size: 16), label: const Text('Assign to broker account'))
          else
            OutlinedButton.icon(onPressed: _saving ? null : () => _unassign(server), icon: const Icon(Icons.link_off, size: 16), label: const Text('Unassign account')),
        ]),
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
