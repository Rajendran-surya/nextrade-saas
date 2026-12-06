import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api_client.dart';

const _blue = Color(0xFF4C8DFF);
const _green = Color(0xFF27C99A);
const _gold = Color(0xFFD8B56D);
const _muted = Color(0xFF91A0B8);

class StaticIpPage extends StatefulWidget {
  const StaticIpPage({super.key});

  @override
  State<StaticIpPage> createState() => _StaticIpPageState();
}

class _StaticIpPageState extends State<StaticIpPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _catalog = {};
  List<dynamic> _servers = [];
  List<dynamic> _accounts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return value['data'];
    return value;
  }

  List<dynamic> _asList(dynamic value) {
    final data = _unwrap(value);
    if (data is List) return data;
    if (data is Map && data['items'] is List) return data['items'] as List;
    return [];
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/api/v1/static-ip/plans'),
        ApiClient.instance.get('/api/v1/static-ip/servers'),
        ApiClient.instance.get('/api/v1/broker-accounts'),
      ]);
      final catalog = _unwrap(results[0].data);
      if (mounted) {
        setState(() {
          _catalog = catalog is Map ? Map<String, dynamic>.from(catalog) : {};
          _servers = _asList(results[1].data);
          _accounts = _asList(results[2].data);
          _loading = false;
        });
      }
    } on DioException catch (e) {
      if (mounted) setState(() { _error = _errorMessage(e); _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _createRequest(Map<String, dynamic> plan) async {
    final phone = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm VPS checkout'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(plan['name']?.toString() ?? 'E2E VPS', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('First month total: ₹${plan['firstMonthTotal'] ?? '—'} including GST and reserved IPv4', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 14),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number with country code', hintText: '+919876543210'),
            ),
            const SizedBox(height: 8),
            const Text('Payment is collected by Razorpay. VPS creation starts only after Razorpay confirms the payment on the server.', style: TextStyle(color: _muted, fontSize: 11)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue to payment')),
        ],
      ),
    );
    if (accepted != true) { phone.dispose(); return; }
    try {
      final response = await ApiClient.instance.post(
        '/api/v1/static-ip/purchase-requests',
        data: {'planCode': plan['code'], 'phone': phone.text.trim()},
      );
      final result = _unwrap(response.data);
      final checkout = result is Map ? result['checkoutUrl']?.toString() : null;
      await _load();
      if (!mounted) return;
      if (checkout == null || checkout.isEmpty) {
        _showMessage('Razorpay did not return a checkout link. No payment was started.', isError: true);
        return;
      }
      final opened = await launchUrl(Uri.parse(checkout), mode: LaunchMode.externalApplication);
      if (!opened) _showMessage('Unable to open Razorpay checkout. No payment was completed.', isError: true);
      else _showMessage('Razorpay checkout opened. Return to NexTrade after payment and refresh the server inventory.');
    } on DioException catch (e) {
      _showMessage(_errorMessage(e), isError: true);
    } catch (e) {
      _showMessage(e.toString(), isError: true);
    } finally {
      phone.dispose();
    }
  }

  Future<void> _registerProvision(Map<String, dynamic> server) async {
    final ip = TextEditingController();
    final order = TextEditingController();
    final key = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Register provisioned VPS'),
        content: SizedBox(
          width: 440,
          child: Form(
            key: key,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: ip,
                decoration: const InputDecoration(labelText: 'Dedicated public IPv4', hintText: '203.0.113.10'),
                validator: (v) => v == null || !RegExp(r'^((25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(25[0-5]|2[0-4]\d|1?\d?\d)$').hasMatch(v.trim()) ? 'Enter a valid IPv4 address' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(controller: order, decoration: const InputDecoration(labelText: 'E2E Networks order / invoice reference (optional)')),
              const SizedBox(height: 12),
              const Text('Only register the IP after Square Brothers has provisioned your VPS.', style: TextStyle(color: _muted, fontSize: 11)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Register IP')),
        ],
      ),
    );
    if (accepted == true) {
      try {
        await ApiClient.instance.patch(
          '/api/v1/static-ip/servers/${server['id']}/provision',
          data: {'publicIpv4': ip.text.trim(), 'externalOrderRef': order.text.trim()},
        );
        await _load();
        _showMessage('VPS IP registered. Verify it from the VPS before assignment.');
      } on DioException catch (e) {
        _showMessage(_errorMessage(e), isError: true);
      }
    }
    ip.dispose();
    order.dispose();
  }

  Future<void> _verifyIp(Map<String, dynamic> server) async {
    final observed = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verify VPS outgoing IPv4'),
        content: SizedBox(width: 440, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Connect to the VPS using SSH and run this command:', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          SelectableText('curl -4 https://api.ipify.org', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontFamily: 'monospace', fontSize: 12)),
          const SizedBox(height: 14),
          TextField(controller: observed, decoration: const InputDecoration(labelText: 'IPv4 returned by the command')),
          const SizedBox(height: 8),
          const Text('This checks the VPS own outgoing address. It does not yet prove NexTrade broker traffic is routed through it.', style: TextStyle(color: _gold, fontSize: 11)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Verify IP')),
        ],
      ),
    );
    if (accepted == true) {
      try {
        await ApiClient.instance.post(
          '/api/v1/static-ip/servers/${server['id']}/verify-ip',
          data: {'observedIpv4': observed.text.trim()},
        );
        await _load();
        _showMessage('VPS public IPv4 verified. You can now assign it to a broker account.');
      } on DioException catch (e) {
        _showMessage(_errorMessage(e), isError: true);
      }
    }
    observed.dispose();
  }

  Future<void> _assign(Map<String, dynamic> server) async {
    if (_accounts.isEmpty) {
      _showMessage('Create a broker connection before assigning a static IP.', isError: true);
      return;
    }
    String? selected;
    final candidates = _accounts.where((item) => item is Map && item['staticIpServer'] == null).toList();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Assign IP to broker account'),
        content: SizedBox(width: 440, child: DropdownButtonFormField<String>(
          value: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Broker account'),
          items: candidates.map((raw) {
            final a = Map<String, dynamic>.from(raw as Map);
            final broker = a['broker'] is Map ? a['broker']['name'] : 'Broker';
            final label = '${a['accountName'] ?? a['clientId'] ?? 'Broker account'} · $broker';
            return DropdownMenuItem(value: a['id']?.toString(), child: Text(label, overflow: TextOverflow.ellipsis));
          }).toList(),
          onChanged: (value) => setLocal(() => selected = value),
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: selected == null ? null : () => Navigator.pop(ctx, selected), child: const Text('Assign IP')),
        ],
      )),
    );
    if (result != null) {
      try {
        await ApiClient.instance.post(
          '/api/v1/static-ip/servers/${server['id']}/assign',
          data: {'brokerAccountId': result},
        );
        await _load();
        _showMessage('IP assigned to the broker account. Broker routing is still disabled until gateway setup is completed.');
      } on DioException catch (e) {
        _showMessage(_errorMessage(e), isError: true);
      }
    }
  }

  Future<void> _unassign(Map<String, dynamic> server) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove broker assignment?'),
        content: const Text('This clears the static IP from the broker account. Broker login and order routing may stop working until another valid IP is configured.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep assignment')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove assignment')),
        ],
      ),
    );
    if (accepted == true) {
      try {
        await ApiClient.instance.delete('/api/v1/static-ip/servers/${server['id']}/assignment');
        await _load();
        _showMessage('Broker assignment removed.');
      } on DioException catch (e) {
        _showMessage(_errorMessage(e), isError: true);
      }
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
    ));
  }

  String _errorMessage(DioException error) {
    final body = error.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return error.message ?? 'Request failed';
  }

  String _money(dynamic value) => '₹${(num.tryParse(value?.toString() ?? '') ?? 0).toStringAsFixed(0)}';
  String _statusLabel(String status) => status.replaceAll('_', ' ');
  Color _statusColor(String status) => switch (status) {
    'ASSIGNED' || 'IP_VERIFIED' => _green,
    'PROVISIONED' => _blue,
    'CANCELLED' => Colors.redAccent,
    _ => _gold,
  };

  @override
  Widget build(BuildContext context) {
    final plans = (_catalog['plans'] is List) ? List<Map<String, dynamic>>.from((_catalog['plans'] as List).map((e) => Map<String, dynamic>.from(e as Map))) : <Map<String, dynamic>>[];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Server & Static IP', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Text('E2E Networks VPS provisioning and dedicated broker egress', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
            ])),
            IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh)),
          ]),
          const SizedBox(height: 18),
          _infoBanner(context),
          const SizedBox(height: 22),
          _sectionTitle(context, 'E2E NETWORKS VPS PLANS', 'One dedicated IPv4 is advertised with each VPS'),
          const SizedBox(height: 12),
          if (_loading && plans.isEmpty) const LinearProgressIndicator(minHeight: 2),
          if (_error != null) _errorBanner(context, _error!),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth > 1120 ? 4 : constraints.maxWidth > 700 ? 2 : 1;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: plans.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 228,
              ),
              itemBuilder: (context, index) => _planCard(context, plans[index]),
            );
          }),
          const SizedBox(height: 24),
          _sectionTitle(context, 'YOUR VPS INVENTORY', '${_servers.length} server request(s) recorded'),
          const SizedBox(height: 12),
          if (_loading && _servers.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator())),
          if (!_loading && _servers.isEmpty) _emptyState(context),
          for (final raw in _servers)
            if (raw is Map) _serverCard(context, Map<String, dynamic>.from(raw)),
          const SizedBox(height: 24),
          _sectionTitle(context, 'IMPLEMENTATION STATUS', 'Current safe rollout state'),
          const SizedBox(height: 12),
          _statusStep(context, '01', 'Provider purchase', 'Manual checkout on Square Brothers. NexTrade does not collect payment.', true),
          _statusStep(context, '02', 'Register and verify IPv4', 'Register the provisioned VPS address and verify it from the VPS terminal.', true),
          _statusStep(context, '03', 'Assign to broker account', 'One VPS record can be assigned to one broker account.', true),
          _statusStep(context, '04', 'Configure dedicated egress gateway', 'Not enabled yet. Requires approved WireGuard/proxy setup and server-side route integration.', false),
          _statusStep(context, '05', 'Route broker API traffic', 'Not active. NexTrade must not claim this IP is being used for orders until end-to-end routing is tested.', false),
          const SizedBox(height: 20),
          Text('Pricing is based on Square Brothers published Linux VPS plans and may change at checkout. 18% GST is additional. Confirm the provider permits the required always-on gateway process before purchasing.', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
        ],
      ),
    );
  }

  Widget _infoBanner(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: _gold.withOpacity(.09), borderRadius: BorderRadius.circular(10), border: Border.all(color: _gold.withOpacity(.32))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.info_outline, color: _gold, size: 20),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Secure checkout and provider provisioning', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(height: 4),
        Text('Pay through Razorpay in NexTrade. After server-side payment verification, NexTrade requests a VPS and reserved IPv4 from E2E Networks. Broker traffic remains blocked until the dedicated gateway is separately configured and verified.', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
      ])),
    ]),
  );

  Widget _sectionTitle(BuildContext context, String title, String subtitle) => Row(children: [
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
      const SizedBox(height: 3),
      Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
    ])),
  ]);

  Widget _planCard(BuildContext context, Map<String, dynamic> plan) {
    final price = num.tryParse(plan['subtotal']?.toString() ?? '') ?? 0;
    final gst = num.tryParse(plan['firstMonthTotal']?.toString() ?? '') ?? price * 1.18;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(plan['name']?.toString() ?? 'VPS', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w900, fontSize: 16))),
          const Icon(Icons.dns_outlined, color: _blue),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_money(price), style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 25, fontWeight: FontWeight.w900)),
          Padding(padding: const EdgeInsets.only(bottom: 4, left: 4), child: Text('/month', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10))),
        ]),
        Text('${_money(gst)} first month incl. GST', style: const TextStyle(color: _muted, fontSize: 10)),
        const SizedBox(height: 12),
        _specLine(context, '${plan['vcpu']} vCPU', '${plan['ramGb']} GB RAM'),
        _specLine(context, '${plan['storageGb']} GB NVMe', '${plan['bandwidthTb']} TB bandwidth'),
        _specLine(context, '1 reserved IPv4', '${plan['region'] ?? 'India'}'),
        const Spacer(),
        SizedBox(width: double.infinity, child: FilledButton(
          onPressed: () => _createRequest(plan),
          child: const Text('Select & purchase'),
        )),
      ]),
    );
  }

  Widget _specLine(BuildContext context, String left, String right) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(children: [
      Expanded(child: Text(left, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10))),
      Expanded(child: Text(right, textAlign: TextAlign.right, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10))),
    ]),
  );

  Widget _serverCard(BuildContext context, Map<String, dynamic> server) {
    final status = server['status']?.toString() ?? 'AWAITING_PURCHASE';
    final assigned = server['assignedBrokerAccount'] is Map ? Map<String, dynamic>.from(server['assignedBrokerAccount'] as Map) : null;
    final ip = server['publicIpv4']?.toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${server['planName'] ?? 'Square Brothers VPS'} · ${server['planCode'] ?? ''}', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w800, fontSize: 13))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: _statusColor(status).withOpacity(.12), borderRadius: BorderRadius.circular(20)), child: Text(_statusLabel(status), style: TextStyle(color: _statusColor(status), fontSize: 9, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.public, size: 15, color: _muted),
          const SizedBox(width: 7),
          Expanded(child: Text(ip ?? 'Public IPv4 not registered yet', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontFamily: 'monospace'))),
          if (server['ipVerifiedAt'] != null) const Icon(Icons.verified, size: 16, color: _green),
        ]),
        if (assigned != null) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Assigned: ${assigned['accountName'] ?? assigned['clientId'] ?? assigned['id']} · ${(assigned['broker'] is Map ? assigned['broker']['name'] : 'Broker')}', style: const TextStyle(color: _green, fontSize: 10)),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text('Egress route: ${_statusLabel(server['routeStatus']?.toString() ?? 'NOT_CONFIGURED')}', style: const TextStyle(color: _gold, fontSize: 10, fontWeight: FontWeight.w700))),
          if (status == 'AWAITING_PAYMENT')
            TextButton(onPressed: () => _registerProvision(server), child: const Text('Register VPS')),
          if (status == 'PROVISIONED')
            FilledButton.tonal(onPressed: () => _verifyIp(server), child: const Text('Verify IPv4')),
          if (status == 'IP_VERIFIED' && assigned == null)
            FilledButton(onPressed: () => _assign(server), child: const Text('Assign account')),
          if (assigned != null)
            TextButton(onPressed: () => _unassign(server), child: const Text('Unassign')),
        ]),
      ]),
    );
  }

  Widget _statusStep(BuildContext context, String number, String title, String detail, bool complete) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 28, height: 28, alignment: Alignment.center, decoration: BoxDecoration(color: (complete ? _green : _gold).withOpacity(.12), borderRadius: BorderRadius.circular(7)), child: Text(number, style: TextStyle(color: complete ? _green : _gold, fontSize: 10, fontWeight: FontWeight.w900))),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 11, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(detail, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
      ])),
      Icon(complete ? Icons.check_circle : Icons.pending_outlined, size: 16, color: complete ? _green : _gold),
    ]),
  );

  Widget _emptyState(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: Theme.of(context).dividerColor)),
    child: Column(children: [
      Icon(Icons.cloud_outlined, size: 30, color: Theme.of(context).hintColor),
      const SizedBox(height: 8),
      Text('No VPS purchases yet', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text('Select an E2E Networks plan above to start your VPS purchase.', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10), textAlign: TextAlign.center),
    ]),
  );

  Widget _errorBanner(BuildContext context, String message) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11)),
  );
}
