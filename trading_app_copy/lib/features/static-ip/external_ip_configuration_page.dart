import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'dart:io';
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

  bool _validIp(String value) => InternetAddress.tryParse(value.trim()) != null;

  Future<void> _addExternalIp() async {
    final provider = TextEditingController(text: 'TrueIP');
    final ipv4 = TextEditingController();
    final ipv6 = TextEditingController();
    final proxyHost = TextEditingController();
    final proxyPort = TextEditingController(text: '11603');
    final proxyUsername = TextEditingController();
    final proxyPassword = TextEditingController();
    String ipFamily = 'IPV4';
    String proxyProtocol = 'http';
    final reference = TextEditingController();
    final notes = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Register TrueIP static IP'),
        content: SizedBox(width: 480, child: Form(
          key: formKey,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: provider, decoration: const InputDecoration(labelText: 'IP provider', helperText: 'Provider name only. Enter your proxy username in Proxy connection details below.'), validator: (v) => v == null || v.trim().isEmpty ? 'Provider is required' : null),
            const SizedBox(height: 10),
            StatefulBuilder(builder: (context, setFormState) => Column(children: [
              DropdownButtonFormField<String>(
                value: ipFamily,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'IP version'),
                items: const [
                  DropdownMenuItem(value: 'IPV4', child: Text('IPv4 only')),
                  DropdownMenuItem(value: 'IPV6', child: Text('IPv6 only · Angel One v2')),
                  DropdownMenuItem(value: 'BOTH', child: Text('Both IPv4 + IPv6')),
                ],
                onChanged: (v) => setFormState(() => ipFamily = v ?? 'IPV4'),
              ),
              if (ipFamily == 'IPV4' || ipFamily == 'BOTH') ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: ipv4,
                  decoration: const InputDecoration(labelText: 'Purchased public IPv4'),
                  validator: (v) => (ipFamily == 'IPV4' || ipFamily == 'BOTH') && (v == null || !_validIpv4(v))
                      ? 'Enter a valid public IPv4 address' : null,
                ),
              ],
              if (ipFamily == 'IPV6' || ipFamily == 'BOTH') ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: ipv6,
                  decoration: const InputDecoration(labelText: 'Purchased public IPv6'),
                  validator: (v) => (ipFamily == 'IPV6' || ipFamily == 'BOTH') && (v == null || InternetAddress.tryParse(v.trim())?.type != InternetAddressType.IPv6)
                      ? 'Enter a valid public IPv6 address' : null,
                ),
              ],
              if (ipFamily != 'IPV4') ...[
                const SizedBox(height: 16),
                const Align(alignment: Alignment.centerLeft, child: Text('Proxy connection details', style: TextStyle(fontWeight: FontWeight.w700))),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: proxyProtocol,
                  decoration: const InputDecoration(labelText: 'Proxy protocol'),
                  items: const [
                    DropdownMenuItem(value: 'http', child: Text('HTTP')),
                    DropdownMenuItem(value: 'https', child: Text('HTTPS')),
                  ],
                  onChanged: (value) => setFormState(() => proxyProtocol = value ?? 'http'),
                ),
                const SizedBox(height: 10),
                TextFormField(controller: proxyHost, decoration: const InputDecoration(labelText: 'Proxy host', hintText: 'e.g. ipv6-mumbai.trueip.in'), validator: (v) => ipFamily != 'IPV4' && (v == null || v.trim().isEmpty) ? 'Proxy host is required' : null),
                const SizedBox(height: 10),
                TextFormField(controller: proxyPort, decoration: const InputDecoration(labelText: 'Proxy port'), keyboardType: TextInputType.number, validator: (v) => ipFamily != 'IPV4' && (v == null || int.tryParse(v) == null || int.parse(v!) < 1 || int.parse(v) > 65535) ? 'Enter a valid proxy port' : null),
                const SizedBox(height: 10),
                TextFormField(controller: proxyUsername, decoration: const InputDecoration(labelText: 'Proxy username'), validator: (v) => ipFamily != 'IPV4' && (v == null || v.trim().isEmpty) ? 'Proxy username is required' : null),
                const SizedBox(height: 10),
                TextFormField(controller: proxyPassword, decoration: const InputDecoration(labelText: 'Proxy password'), obscureText: true, validator: (v) => ipFamily != 'IPV4' && (v == null || v.isEmpty) ? 'Proxy password is required' : null),
              ],
            ])),
            const SizedBox(height: 10),
            TextFormField(controller: reference, decoration: const InputDecoration(labelText: 'Provider service / order reference')),
            const SizedBox(height: 10),
            TextFormField(controller: notes, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Notes', hintText: 'Optional provider details')),
            const SizedBox(height: 12),
            const Text('You can assign this IP to a broker account after registration. Broker API access remains blocked until its real egress gateway and route are configured and verified.', style: TextStyle(fontSize: 11)),
          ])),
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true); }, child: const Text('Save IP')),
        ],
      ),
    );
    if (submitted == true && mounted) {
      setState(() => _saving = true);
      try {
        await ApiClient.instance.post('/api/v1/static-ip/external', data: {
          'provider': provider.text.trim(),
          'publicIpv4': ipv4.text.trim().isEmpty ? null : ipv4.text.trim(),
          'publicIpv6': ipv6.text.trim().isEmpty ? null : ipv6.text.trim(),
          'ipFamily': ipFamily,
          'proxyProtocol': proxyProtocol,
          'proxyHost': ipFamily == 'IPV4' ? null : proxyHost.text.trim(),
          'proxyPort': ipFamily == 'IPV4' ? null : int.parse(proxyPort.text.trim()),
          'proxyUsername': ipFamily == 'IPV4' ? null : proxyUsername.text.trim(),
          'proxyPassword': ipFamily == 'IPV4' ? null : proxyPassword.text,
          'serviceReference': reference.text.trim(),
          'notes': notes.text.trim(),
        });
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('External IP registered successfully.')));
        await _load();
      } on DioException catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save IP: ${_message(e)}')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save IP: $e')));
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    provider.dispose(); ipv4.dispose(); ipv6.dispose(); reference.dispose(); notes.dispose(); proxyHost.dispose(); proxyPort.dispose(); proxyUsername.dispose(); proxyPassword.dispose();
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
