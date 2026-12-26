import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/trading_service.dart';

class TradingGroupsPage extends StatefulWidget {
  const TradingGroupsPage({super.key});
  @override
  State<TradingGroupsPage> createState() => _TradingGroupsPageState();
}

class _TradingGroupsPageState extends State<TradingGroupsPage> {
  final _service = TradingService();
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _accounts = [];
  bool _loading = true;
  String? _error;

  dynamic _unwrap(dynamic value) {
    if (value is Response) value = value.data;
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  String _message(Object error) {
    if (error is DioException) {
      final body = error.response?.data;
      if (body is Map && body['message'] != null) return body['message'].toString();
      if (body is Map && body['error'] is Map) return body['error']['message']?.toString() ?? error.message ?? 'Request failed';
      return error.message ?? 'Request failed';
    }
    return error.toString();
  }

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final values = await Future.wait([_service.getGroups(), _service.getBrokerAccounts()]);
      final groups = _unwrap(values[0]);
      final accounts = _unwrap(values[1]);
      if (mounted) setState(() {
        _groups = groups is List ? groups.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
        _accounts = accounts is List ? accounts.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = _message(e); _loading = false; });
    }
  }

  String _accountLabel(Map<String, dynamic> account) =>
      '${account['accountName'] ?? account['clientId'] ?? 'Broker account'} · ${account['broker'] is Map ? account['broker']['displayName'] ?? account['broker']['code'] : 'Broker'}';

  Widget _status(String value, {bool online = false}) {
    final good = online || const {'ACTIVE','CONNECTED','AUTHENTICATED'}.contains(value.toUpperCase());
    final color = good ? const Color(0xFF20B889) : const Color(0xFFD5A64C);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
      child: Text(value.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w900)));
  }

  Future<void> _createGroup() async {
    final name = TextEditingController();
    final description = TextEditingController();
    String? masterId;
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
      title: const Text('Create trade community'),
      content: SizedBox(width: 420, child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Community name'), validator: (v) => v == null || v.trim().isEmpty ? 'Community name is required' : null),
        const SizedBox(height: 12),
        TextFormField(controller: description, maxLines: 2, decoration: const InputDecoration(labelText: 'Description (optional)')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: masterId, decoration: const InputDecoration(labelText: 'Master broker account'),
          items: _accounts.map((a) => DropdownMenuItem(value: a['id'].toString(), child: Text(_accountLabel(a), overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) => setDialog(() => masterId = v),
        ),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Create community')),
      ],
    )));
    if (saved == true) {
      try { await _service.createGroup({'name': name.text.trim(), 'description': description.text.trim(), if (masterId != null) 'masterAccountId': masterId}); await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
    }
    name.dispose();
    description.dispose();
  }

  Future<void> _editGroup(Map<String, dynamic> group) async {
    final name = TextEditingController(text: group['name']?.toString() ?? '');
    final description = TextEditingController(text: group['description']?.toString() ?? '');
    final form = GlobalKey<FormState>();
    String status = group['status']?.toString() ?? 'ACTIVE';
    String masterId = group['masterAccountId']?.toString() ?? '';
    if (!_accounts.any((account) => account['id']?.toString() == masterId)) masterId = '';
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Edit trade community'),
        content: SizedBox(width: 440, child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Community name'),
            validator: (v) => v == null || v.trim().isEmpty ? 'Community name is required' : null),
          const SizedBox(height: 10),
          TextFormField(controller: description, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: masterId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Master broker account'),
            items: [
              const DropdownMenuItem(value: '', child: Text('No master account')),
              ..._accounts.map((a) => DropdownMenuItem(value: a['id'].toString(),
                child: Text(_accountLabel(a), overflow: TextOverflow.ellipsis))),
            ],
            onChanged: (v) => setDialog(() => masterId = v ?? ''),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: status,
            decoration: const InputDecoration(labelText: 'Community status'),
            items: const [
              DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
              DropdownMenuItem(value: 'INACTIVE', child: Text('Inactive')),
            ],
            onChanged: (v) => setDialog(() => status = v ?? 'ACTIVE'),
          ),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(ctx, true); },
            child: const Text('Save changes')),
        ],
      ),
    ));
    if (saved == true) {
      try {
        await _service.updateGroup(group['id'].toString(), {
          'name': name.text.trim(),
          'description': description.text.trim(),
          'status': status,
          'masterAccountId': masterId.isEmpty ? null : masterId,
        });
        await _load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
    name.dispose();
    description.dispose();
  }

  Future<void> _deleteGroup(Map<String, dynamic> group) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete trade community?'),
      content: Text('Delete "${group['name'] ?? 'this trade community'}"? This removes the trade community from the active workspace.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent), child: const Text('Delete community')),
      ],
    ));
    if (yes == true) {
      try { await _service.deleteGroup(group['id'].toString()); await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
    }
  }

  Future<void> _addChild(Map<String, dynamic> group) async {
    final masterId = group['masterAccountId']?.toString();
    final children = (group['groupAccounts'] is List ? group['groupAccounts'] as List : <dynamic>[])
        .whereType<Map>().map((e) => e['brokerAccount'] is Map ? e['brokerAccount']['id']?.toString() : e['brokerAccountId']?.toString()).whereType<String>().toSet();
    final options = _accounts.where((a) => a['id']?.toString() != masterId && !children.contains(a['id']?.toString())).toList();
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No eligible child broker accounts. The master account is excluded.')));
      return;
    }
    String? selected = options.first['id']?.toString();
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
      title: Text('Add child · ${group['name'] ?? ''}'),
      content: SizedBox(width: 420, child: DropdownButtonFormField<String>(
        value: selected, isExpanded: true, decoration: const InputDecoration(labelText: 'Child broker account'),
        items: options.map((a) => DropdownMenuItem(value: a['id'].toString(), child: Text(_accountLabel(a), overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (v) => setDialog(() => selected = v),
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add child')),
      ],
    )));
    if (saved == true && selected != null) {
      try { await _service.addGroupChild(group['id'].toString(), {'brokerAccountId': selected}); await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
    }
  }

  Future<void> _removeChild(Map<String, dynamic> child) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Remove child account?'),
      content: Text('Remove ${child['brokerAccount']?['accountName'] ?? 'this account'} from the trade community?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
      ],
    ));
    if (yes == true) {
      try { await _service.removeGroupChild(child['id'].toString()); await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
    }
  }

  Widget _accountRow(Map<String, dynamic> account, {String role = 'CHILD', Map<String, dynamic>? link}) {
    final connected = account['authStatus'] == 'AUTHENTICATED' && account['connectionStatus'] == 'CONNECTED' && account['accountStatus'] == 'ACTIVE';
    return ListTile(
      dense: true,
      leading: Icon(role == 'MASTER' ? Icons.workspace_premium_rounded : Icons.account_balance_rounded, color: role == 'MASTER' ? const Color(0xFFD5A64C) : Theme.of(context).colorScheme.primary),
      title: Text(_accountLabel(account), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      subtitle: Text('Client ID: ${account['clientId'] ?? '—'}', style: const TextStyle(fontSize: 10)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        _status(connected ? 'CONNECTED' : (account['authStatus'] ?? 'LOGIN REQUIRED').toString(), online: connected),
        if (role == 'CHILD' && link != null) IconButton(tooltip: 'Remove child', onPressed: () => _removeChild(link), icon: const Icon(Icons.remove_circle_outline, size: 18)),
      ]),
    );
  }

  Widget _groupCard(Map<String, dynamic> group) {
    final master = group['masterAccount'] is Map ? Map<String, dynamic>.from(group['masterAccount']) : null;
    final masterId = group['masterAccountId']?.toString();
    final children = (group['groupAccounts'] is List ? group['groupAccounts'] as List : <dynamic>[])
        .whereType<Map>().map((e) => Map<String, dynamic>.from(e))
        .where((link) => link['isMaster'] != true && link['brokerAccountId']?.toString() != masterId)
        .toList();
    return Card(margin: const EdgeInsets.only(bottom: 14), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(group['name']?.toString() ?? 'Trade community', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text('${group['groupCode'] ?? ''} · ${children.length} child accounts', style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
        ])),
        _status(group['status']?.toString() ?? 'UNKNOWN'),
        IconButton(tooltip: 'Edit community', onPressed: () => _editGroup(group), icon: const Icon(Icons.edit_outlined, size: 18)),
        IconButton(tooltip: 'Delete community', onPressed: () => _deleteGroup(group), icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent)),
        IconButton(tooltip: 'Add child account', onPressed: () => _addChild(group), icon: const Icon(Icons.person_add_alt_1_rounded)),
      ]),
      const Divider(height: 18),
      if (master == null) const Text('Master account not assigned', style: TextStyle(fontSize: 11, color: Colors.orange))
      else _accountRow(master, role: 'MASTER'),
      for (final child in children)
        if (child['brokerAccount'] is Map) _accountRow(Map<String, dynamic>.from(child['brokerAccount']), role: 'CHILD', link: child),
    ])));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Trade Communities', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
          SizedBox(height: 4), Text('Manage master and child broker accounts', style: TextStyle(fontSize: 11)),
        ])),
        IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh)),
        FilledButton.icon(onPressed: _createGroup, icon: const Icon(Icons.add, size: 17), label: const Text('New community')),
      ]),
      const SizedBox(height: 14),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!), TextButton(onPressed: _load, child: const Text('Retry'))]))
        : _groups.isEmpty ? const Center(child: Text('Create your first trade community'))
        : RefreshIndicator(onRefresh: _load, child: ListView(children: _groups.map(_groupCard).toList()))),
    ]),
  );
}
