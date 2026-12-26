import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';

const _crudBg = Color(0xFF080D18);
const _crudPanel = Color(0xFF111A2B);
const _crudLine = Color(0xFF24334B);
const _crudBlue = Color(0xFF4D8DFF);
const _crudMuted = Color(0xFF91A0B8);
const _crudRed = Color(0xFFFF6B78);

class CrudResourcePage extends StatefulWidget {
  final String title;
  final String endpoint;
  final bool isSuperAdmin;
  final bool isTenantAdmin;
  final bool canTrade;
  final bool canManageWatchlists;
  const CrudResourcePage({super.key, required this.title, required this.endpoint, this.isSuperAdmin = false, this.isTenantAdmin = false, this.canTrade = false, this.canManageWatchlists = false});

  @override
  State<CrudResourcePage> createState() => _CrudResourcePageState();
}

class _CrudResourcePageState extends State<CrudResourcePage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<dynamic> _items = [];

  String get _kind {
    switch (widget.title) {
      case 'Trade Communities': return 'groups';
      case 'Broker accounts': return 'brokers';
      case 'Watchlists': return 'watchlists';
      case 'Users': return 'users';
      case 'Roles & access': return 'roles';
      case 'Tenants': return 'tenants';
      case 'Subscriptions': return 'plans';
      case 'Settings': return 'settings';
      case 'Menus & modules': return 'menus';
      case 'Modules': return 'modules';
      case 'Signals': return 'signals';
      case 'Notifications': return 'notifications';
      default: return 'readonly';
    }
  }

  bool get _canCreate =>
      (const {'groups','brokers','users','roles','settings','menus','modules'}.contains(_kind) && widget.isTenantAdmin) ||
      (_kind == 'watchlists' && widget.canManageWatchlists) ||
      (_kind == 'signals' && widget.canTrade) ||
      _kind == 'notifications' ||
      (_kind == 'tenants' && widget.isSuperAdmin) ||
      (_kind == 'plans' && widget.isSuperAdmin);
  bool get _canEdit =>
      (const {'groups','brokers','users','roles','settings','menus','modules','tenants'}.contains(_kind) && widget.isTenantAdmin) ||
      (_kind == 'watchlists' && widget.canManageWatchlists) ||
      (_kind == 'notifications') ||
      (_kind == 'plans' && widget.isSuperAdmin);
  bool get _canDelete =>
      (const {'groups','brokers','users','roles','settings','menus','modules'}.contains(_kind) && widget.isTenantAdmin) ||
      (_kind == 'watchlists' && widget.canManageWatchlists) ||
      (_kind == 'tenants' && widget.isSuperAdmin);

  @override
  void initState() { super.initState(); _load(); }

  @override
  void didUpdateWidget(covariant CrudResourcePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endpoint != widget.endpoint || oldWidget.title != widget.title) _load();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    if (value is Map && value['items'] is List) return value['items'];
    return value;
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final response = await ApiClient.instance.get(widget.endpoint);
      final value = _unwrap(response.data);
      final rows = value is List ? value : value is Map ? [value] : <dynamic>[];
      if (mounted) setState(() { _items = rows; _loading = false; });
    } on DioException catch (e) {
      if (mounted) setState(() { _error = _message(e); _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  List<Map<String, String>> _fields([Map<String, dynamic>? existing]) {
    final values = <String, Map<String, String>>{
      'groups': {
        'name':'text','description':'text','maxChildAccounts':'int','masterAccountId':'accountSelect',
      },
      'brokers': {
        'brokerId':'brokerSelect','accountName':'text','clientId':'text','staticIp':'text','apiKey':'password','apiSecret':'password','accessToken':'password','refreshToken':'password',
      },
      'watchlists': {'name':'text'},
      'users': {
        'email':'text','password':'password','firstName':'text','lastName':'text','roleCode':'text',
      },
      'roles': {'name':'text','code':'text'},
      'tenants': {'name':'text','slug':'text'},
      'plans': {'name':'text','code':'text','monthlyPrice':'number','currency':'text','interval':'text'},
      'settings': {'key':'text','value':'text'},
      'menus': {'name':'text','code':'text','route':'text','icon':'text'},
      'modules': {'name':'text','code':'text','description':'text','route':'text','icon':'text'},
      'signals': {'groupId':'groupSelect','symbol':'text','exchange':'text','transactionType':'sideSelect','quantity':'int','orderType':'orderTypeSelect','productType':'text','price':'number'},
      'notifications': {'eventType':'text','type':'text','channel':'text','isEnabled':'text'},
    };
    final spec = values[_kind] ?? <String, String>{};
    if (_kind == 'users' && widget.isSuperAdmin) spec['tenantId'] = 'text';
    return spec.entries.map((entry) => {
      'name': entry.key,
      'type': entry.value,
      'initial': existing?[entry.key]?.toString() ?? (entry.key == 'exchange' ? 'NSE' : entry.key == 'orderType' ? 'MARKET' : entry.key == 'transactionType' ? 'BUY' : entry.key == 'channel' ? 'IN_APP' : entry.key == 'isEnabled' ? 'true' : ''),
    }).toList();
  }

  String _label(String value) => value.replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m[1]}').replaceFirst(value[0], value[0].toUpperCase());

  Future<void> _editor({Map<String, dynamic>? existing}) async {
    final id = existing?['id']?.toString();
    final fields = _fields(existing);
    List<Map<String, dynamic>> referenceOptions = [];
    if (_kind == 'brokers' || _kind == 'groups' || _kind == 'signals') {
      try {
        final lookupPath = _kind == 'brokers' ? '/api/v1/broker-accounts/brokers' : _kind == 'signals' ? '/api/v1/groups' : '/api/v1/broker-accounts';
        final lookupResponse = await ApiClient.instance.get(lookupPath);
        final lookupData = _unwrap(lookupResponse.data);
        referenceOptions = (lookupData is List ? lookupData : <dynamic>[])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      } on DioException catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
        return;
      }
    }
    final controllers = <String, TextEditingController>{
      for (final field in fields) field['name']!: TextEditingController(text: field['initial']!)
    };
    final formKey = GlobalKey<FormState>();
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(existing == null ? 'Create ${widget.title.replaceAll('& access','')}' : 'Edit ${widget.title}', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        content: SizedBox(width: 460, child: Form(
          key: formKey,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final field in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: (field['type'] == 'brokerSelect' || field['type'] == 'accountSelect' || field['type'] == 'groupSelect' || field['type'] == 'sideSelect' || field['type'] == 'orderTypeSelect')
                    ? DropdownButtonFormField<String>(
                        value: controllers[field['name']]!.text.isEmpty ? null : controllers[field['name']]!.text,
                        isExpanded: true,
                        dropdownColor: Theme.of(context).colorScheme.surface,
                        decoration: InputDecoration(labelText: _label(field['name']!), labelStyle: const TextStyle(color: _crudMuted)),
                        items: [
                          if (field['type'] == 'accountSelect') const DropdownMenuItem<String>(value: '', child: Text('No master account')),
                          if (field['type'] == 'sideSelect') const DropdownMenuItem<String>(value: 'BUY', child: Text('BUY')),
                          if (field['type'] == 'sideSelect') const DropdownMenuItem<String>(value: 'SELL', child: Text('SELL')),
                          if (field['type'] == 'orderTypeSelect') const DropdownMenuItem<String>(value: 'MARKET', child: Text('MARKET')),
                          if (field['type'] == 'orderTypeSelect') const DropdownMenuItem<String>(value: 'LIMIT', child: Text('LIMIT')),
                          ...referenceOptions.map((item) => DropdownMenuItem<String>(
                            value: item['id']?.toString(),
                            child: Text(
                              field['type'] == 'brokerSelect'
                                ? (item['displayName'] ?? item['name'] ?? item['code'] ?? 'Broker').toString()
                                : field['type'] == 'groupSelect'
                                  ? (item['name'] ?? item['groupCode'] ?? item['id'] ?? 'Trade community').toString()
                                  : (item['accountName'] ?? item['clientId'] ?? item['id'] ?? 'Account').toString(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          )),
                        ],
                        onChanged: (value) => controllers[field['name']]!.text = value ?? '',
                        validator: (value) => (field['type'] == 'brokerSelect' || field['type'] == 'groupSelect') && (value == null || value.isEmpty) ? 'Make a selection' : null,
                      )
                    : TextFormField(
                        controller: controllers[field['name']]!,
                        obscureText: field['type'] == 'password',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                        decoration: InputDecoration(
                          labelText: _label(field['name']!),
                          labelStyle: const TextStyle(color: _crudMuted),
                          hintText: field['name'] == 'roleCode' ? 'super_admin, saas_admin, trader or viewer' : field['name'] == 'tenantId' ? 'Tenant ID (leave blank for platform tenant)' : null,
                          hintStyle: TextStyle(color: Theme.of(context).hintColor, fontSize: 11),
                          enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: _crudLine)),
                          focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: _crudBlue)),
                        ),
                        validator: (value) {
                          final required = const {'name','email','code','slug','groupId','symbol','quantity','key'}.contains(field['name']) || (field['name'] == 'password' && existing == null);
                          if (required && (value == null || value.trim().isEmpty)) return '${_label(field['name']!)} is required';
                          if (field['type'] == 'int' && value != null && value.trim().isNotEmpty && int.tryParse(value.trim()) == null) return 'Enter a whole number';
                          if (field['name'] == 'quantity' && value != null && value.trim().isNotEmpty && (int.tryParse(value.trim()) ?? 0) <= 0) return 'Quantity must be greater than zero';
                          if (field['type'] == 'number' && value != null && value.trim().isNotEmpty && double.tryParse(value.trim()) == null) return 'Enter a valid number';
                          return null;
                        },
                      ),
              ),
            if (_kind == 'brokers' || _kind == 'groups')
              const Text('IDs must refer to records already created in this tenant.', style: TextStyle(color: _crudMuted, fontSize: 11)),
          ])),
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (!formKey.currentState!.validate()) return;
            final result = <String, dynamic>{};
            for (final field in fields) {
              final key = field['name']!;
              final value = controllers[key]!.text.trim();
              if (value.isEmpty) continue;
              switch (field['type']) {
                case 'int': result[key] = int.parse(value); break;
                case 'number': result[key] = double.parse(value); break;
                default: result[key] = value;
              }
            }
            Navigator.pop(dialogContext, result);
          }, child: Text(existing == null ? 'Create' : 'Save changes')),
        ],
      ),
    );
    for (final controller in controllers.values) { controller.dispose(); }
    if (payload == null || !mounted) return;
    setState(() => _saving = true);
    try {
      if (_kind == 'settings' || _kind == 'notifications') {
        // These resources expose an upsert endpoint, not PATCH /:id.
        await ApiClient.instance.post(widget.endpoint, data: payload);
      } else if (existing == null) {
        await ApiClient.instance.post(widget.endpoint, data: payload);
      } else {
        await ApiClient.instance.patch('${widget.endpoint}/$id', data: payload);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(existing == null ? 'Record created' : 'Record updated')));
        await _load();
      }
    } on DioException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  Future<void> _assignTenantPlan() async {
    final options = _items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    if (options.isEmpty) return;
    String? selectedId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text('Assign subscription plan', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          content: SizedBox(
            width: 420,
            child: DropdownButtonFormField<String>(
              value: selectedId,
              isExpanded: true,
              dropdownColor: Theme.of(context).colorScheme.surface,
              decoration: const InputDecoration(labelText: 'Available plan'),
              items: options.map((item) => DropdownMenuItem<String>(
                value: item['id'].toString(),
                child: Text('${item['name']} · ${item['currency'] ?? 'INR'} ${item['monthlyPrice'] ?? item['price'] ?? ''}'),
              )).toList(),
              onChanged: (value) => setDialogState(() => selectedId = value),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: selectedId == null ? null : () => Navigator.pop(dialogContext, true), child: const Text('Assign / Change')),
          ],
        ),
      ),
    );
    if (confirmed != true || selectedId == null) return;
    try {
      await ApiClient.instance.patch('/api/v1/subscriptions/tenant', data: {'planId': selectedId});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tenant subscription updated')));
    } on DioException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text('Delete record?', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        content: const Text('This action will remove or deactivate this record according to the API rules.', style: TextStyle(color: _crudMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: _crudRed), onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiClient.instance.delete('${widget.endpoint}/$id');
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Record deleted'))); await _load(); }
    } on DioException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
    }
  }


  Future<void> _manageGroupChildren(String groupId, Map<String, dynamic> row) async {
    try {
      final response = await ApiClient.instance.get('/api/v1/broker-accounts');
      final raw = _unwrap(response.data);
      final accounts = (raw is List ? raw : <dynamic>[])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final children = ((row['groupAccounts'] as List?) ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      String? selectedAccountId;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final linkedIds = children.map((item) => item['brokerAccountId']?.toString()).toSet();
            final available = accounts.where((item) => !linkedIds.contains(item['id']?.toString())).toList();
            return AlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Text('Trade community child accounts', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
              content: SizedBox(
                width: 520,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (available.isNotEmpty)
                    Row(children: [
                      Expanded(child: DropdownButtonFormField<String>(
                        value: selectedAccountId,
                        isExpanded: true,
                        dropdownColor: Theme.of(context).colorScheme.surface,
                        decoration: const InputDecoration(labelText: 'Broker account'),
                        items: available.map((item) => DropdownMenuItem<String>(
                          value: item['id'].toString(),
                          child: Text((item['accountName'] ?? item['clientId'] ?? item['id']).toString(), overflow: TextOverflow.ellipsis),
                        )).toList(),
                        onChanged: (value) => setDialogState(() => selectedAccountId = value),
                      )),
                      IconButton(
                        tooltip: 'Add child account',
                        onPressed: selectedAccountId == null ? null : () async {
                          try {
                            final result = await ApiClient.instance.post('/api/v1/groups/$groupId/children', data: {'brokerAccountId': selectedAccountId, 'config': {}});
                            final added = _unwrap(result.data);
                            if (added is Map) children.add(Map<String, dynamic>.from(added));
                            setDialogState(() => selectedAccountId = null);
                          } on DioException catch (error) {
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
                          }
                        },
                        icon: const Icon(Icons.add_circle, color: _crudBlue),
                      ),
                    ])
                  else
                    const Text('No unlinked broker accounts available.', style: TextStyle(color: _crudMuted)),
                  const SizedBox(height: 10),
                  Flexible(child: ListView(
                    shrinkWrap: true,
                    children: children.map((child) {
                      final account = child['brokerAccount'] is Map ? Map<String, dynamic>.from(child['brokerAccount']) : <String, dynamic>{};
                      return ListTile(
                        dense: true,
                        title: Text((account['accountName'] ?? account['clientId'] ?? child['brokerAccountId'] ?? 'Broker account').toString(), style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12)),
                        subtitle: Text('Multiplier: ${child['quantityMultiplier'] ?? 1}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
                        trailing: IconButton(
                          tooltip: 'Remove child',
                          icon: const Icon(Icons.link_off, color: _crudRed),
                          onPressed: () async {
                            try {
                              await ApiClient.instance.delete('/api/v1/groups/children/${child['id']}');
                              setDialogState(() => children.remove(child));
                            } on DioException catch (error) {
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
                            }
                          },
                        ),
                      );
                    }).toList(),
                  )),
                ]),
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
            );
          },
        ),
      );
      if (mounted) await _load();
    } on DioException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
    }
  }

  Future<void> _grantRolePermission(String roleId, Map<String, dynamic> row) async {
    try {
      final response = await ApiClient.instance.get('/api/v1/roles/permissions');
      final raw = _unwrap(response.data);
      final options = (raw is List ? raw : <dynamic>[])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final assigned = ((row['rolePermissions'] as List?) ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      String? selectedId;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final assignedIds = assigned.map((item) {
              final permission = item['permission'] is Map ? item['permission'] as Map : {};
              return (item['permissionId'] ?? permission['id'])?.toString();
            }).toSet();
            final remaining = options.where((item) => !assignedIds.contains(item['id']?.toString())).toList();
            return AlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Text('Role permissions', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
              content: SizedBox(
                width: 520,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (remaining.isNotEmpty)
                    Row(children: [
                      Expanded(child: DropdownButtonFormField<String>(
                        value: selectedId,
                        isExpanded: true,
                        dropdownColor: Theme.of(context).colorScheme.surface,
                        decoration: const InputDecoration(labelText: 'Available permission'),
                        items: remaining.map((item) => DropdownMenuItem<String>(
                          value: item['id'].toString(),
                          child: Text(item['code']?.toString() ?? item['name']?.toString() ?? 'Permission'),
                        )).toList(),
                        onChanged: (value) => setDialogState(() => selectedId = value),
                      )),
                      IconButton(
                        tooltip: 'Grant permission',
                        onPressed: selectedId == null ? null : () async {
                          try {
                            await ApiClient.instance.post('/api/v1/roles/$roleId/permissions', data: {'permissionId': selectedId});
                            final permission = remaining.firstWhere((item) => item['id'].toString() == selectedId);
                            assigned.add({'permissionId': selectedId, 'permission': permission});
                            setDialogState(() => selectedId = null);
                          } on DioException catch (error) {
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
                          }
                        },
                        icon: const Icon(Icons.add_circle, color: _crudBlue),
                      ),
                    ]),
                  const SizedBox(height: 12),
                  const Align(alignment: Alignment.centerLeft, child: Text('Assigned permissions', style: TextStyle(color: _crudMuted, fontSize: 11, fontWeight: FontWeight.w700))),
                  Flexible(child: ListView(
                    shrinkWrap: true,
                    children: assigned.map((item) {
                      final permission = item['permission'] is Map ? Map<String, dynamic>.from(item['permission']) : <String, dynamic>{};
                      final permissionId = (item['permissionId'] ?? permission['id'])?.toString() ?? '';
                      return ListTile(
                        dense: true,
                        title: Text(permission['code']?.toString() ?? 'Permission', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 11)),
                        trailing: IconButton(
                          tooltip: 'Revoke permission',
                          icon: const Icon(Icons.remove_circle_outline, color: _crudRed),
                          onPressed: permissionId.isEmpty ? null : () async {
                            try {
                              await ApiClient.instance.delete('/api/v1/roles/$roleId/permissions/$permissionId');
                              setDialogState(() => assigned.remove(item));
                            } on DioException catch (error) {
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
                            }
                          },
                        ),
                      );
                    }).toList(),
                  )),
                ]),
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
            );
          },
        ),
      );
      if (mounted) await _load();
    } on DioException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
    }
  }

  Future<void> _manageWatchlistSymbols(String watchlistId, Map<String, dynamic> row) async {
    final symbols = ((row['symbols'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text('Watchlist instruments', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          content: SizedBox(
            width: 480,
            height: 320,
            child: symbols.isEmpty
                ? const Center(child: Text('No instruments added yet.', style: TextStyle(color: _crudMuted)))
                : ListView(
                    children: symbols.map((item) {
                      final instrument = item['instrument'] is Map
                          ? Map<String, dynamic>.from(item['instrument'])
                          : <String, dynamic>{};
                      final symbol = (instrument['symbol'] ?? item['symbol'] ?? 'Instrument').toString();
                      final exchange = (instrument['exchange'] ?? item['exchange'] ?? '').toString();
                      return ListTile(
                        dense: true,
                        title: Text(symbol, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12)),
                        subtitle: Text(exchange, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
                        trailing: IconButton(
                          tooltip: 'Remove instrument',
                          icon: const Icon(Icons.remove_circle_outline, color: _crudRed),
                          onPressed: item['id'] == null ? null : () async {
                            try {
                              await ApiClient.instance.delete('/api/v1/watchlists/symbols/${item['id']}');
                              setDialogState(() => symbols.remove(item));
                            } on DioException catch (error) {
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(_message(error))),
                              );
                            }
                          },
                        ),
                      );
                    }).toList(),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _addWatchlistSymbol(watchlistId);
              },
              child: const Text('Add instrument'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _addWatchlistSymbol(String id) async {
    final searchController = TextEditingController();
    List<Map<String, dynamic>> results = [];
    String? selectedId;
    bool searching = false;
    String? searchError;
    final instrumentId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: Text('Find instrument', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(child: TextField(
                    controller: searchController,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(labelText: 'Symbol or company name', labelStyle: TextStyle(color: _crudMuted)),
                    onSubmitted: (_) async {
                      final query = searchController.text.trim();
                      if (query.isEmpty) return;
                      setDialogState(() { searching = true; searchError = null; });
                      try {
                        final response = await ApiClient.instance.get('/api/v1/market-data/instruments/search', queryParameters: {'q': query});
                        final raw = _unwrap(response.data);
                        final rows = raw is List ? raw : <dynamic>[];
                        setDialogState(() {
                          results = rows.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
                          searching = false;
                        });
                      } on DioException catch (error) {
                        setDialogState(() { searchError = _message(error); searching = false; });
                      }
                    },
                  )),
                  IconButton(
                    tooltip: 'Search',
                    onPressed: searching ? null : () async {
                      final query = searchController.text.trim();
                      if (query.isEmpty) return;
                      setDialogState(() { searching = true; searchError = null; });
                      try {
                        final response = await ApiClient.instance.get('/api/v1/market-data/instruments/search', queryParameters: {'q': query});
                        final raw = _unwrap(response.data);
                        final rows = raw is List ? raw : <dynamic>[];
                        setDialogState(() {
                          results = rows.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
                          searching = false;
                        });
                      } on DioException catch (error) {
                        setDialogState(() { searchError = _message(error); searching = false; });
                      }
                    },
                    icon: const Icon(Icons.search, color: _crudBlue),
                  ),
                ]),
                const SizedBox(height: 10),
                if (searching) const LinearProgressIndicator(minHeight: 2),
                if (searchError != null) Text(searchError!, style: const TextStyle(color: _crudRed, fontSize: 11)),
                if (!searching && results.isEmpty && searchError == null)
                  const Text('Search the instrument catalog to choose a symbol.', style: TextStyle(color: _crudMuted, fontSize: 11)),
                if (results.isNotEmpty)
                  SizedBox(
                    height: 260,
                    child: ListView(
                      shrinkWrap: true,
                      children: results.map((item) {
                        final itemId = item['id']?.toString() ?? '';
                        final symbol = item['symbol']?.toString() ?? 'Instrument';
                        final exchange = item['exchange']?.toString() ?? '';
                        final name = item['name']?.toString() ?? '';
                        return RadioListTile<String>(
                          dense: true,
                          value: itemId,
                          groupValue: selectedId,
                          onChanged: (value) => setDialogState(() => selectedId = value),
                          title: Text('$symbol · $exchange', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12)),
                          subtitle: Text(name, style: const TextStyle(color: _crudMuted, fontSize: 10)),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(onPressed: selectedId == null ? null : () => Navigator.pop(dialogContext, selectedId), child: const Text('Add to watchlist')),
          ],
        ),
      ),
    );
    searchController.dispose();
    if (instrumentId == null || instrumentId.isEmpty) return;
    try {
      await ApiClient.instance.post('${widget.endpoint}/$id/symbols', data: {'instrumentId': instrumentId});
      await _load();
    } on DioException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error))));
    }
  }

  String _message(DioException error) {
    final body = error.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return error.message ?? 'Request failed';
  }

  String _title(Map<String, dynamic> row) =>
      (row['name'] ?? row['accountName'] ?? row['symbol'] ?? row['email'] ?? row['key'] ?? row['code'] ?? row['id'] ?? 'Record').toString();

  String _subtitle(Map<String, dynamic> row) => row.entries
      .where((entry) => (entry.key != 'id' || (_kind == 'tenants' && widget.isSuperAdmin)) && entry.value != null && entry.value is! Map && entry.value is! List && entry.key != 'passwordHash')
      .take(4)
      .map((entry) => '${entry.key}: ${entry.value}')
      .join('   ·   ');

  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.title, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 23, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(_canCreate ? 'Manage records connected to the live API' : 'Live records · read-only API access', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
          ])),
          IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh, color: _crudMuted)),
          if (_kind == 'plans' && widget.isTenantAdmin && !widget.isSuperAdmin) OutlinedButton.icon(onPressed: _items.isEmpty ? null : _assignTenantPlan, icon: const Icon(Icons.assignment_turned_in_outlined, size: 17), label: const Text('Assign plan')),
          if (_canCreate) FilledButton.icon(onPressed: _saving ? null : () => _editor(), icon: const Icon(Icons.add, size: 17), label: const Text('Create')),
        ]),
      ),
      if (_saving) const LinearProgressIndicator(minHeight: 2, color: _crudBlue, backgroundColor: _crudLine),
      Expanded(child: _loading
        ? const Center(child: CircularProgressIndicator(color: _crudBlue))
        : _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off, color: _crudRed, size: 32),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Retry')),
            ])))
          : _items.isEmpty
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.inbox_outlined, color: _crudMuted, size: 36),
                const SizedBox(height: 10),
                Text('No ${widget.title} found', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (_canCreate) FilledButton.icon(onPressed: () => _editor(), icon: const Icon(Icons.add), label: const Text('Create first record')),
              ]))
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                itemCount: _items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 9),
                itemBuilder: (context, index) {
                  final raw = _items[index];
                  final row = raw is Map ? Map<String, dynamic>.from(raw) : {'value': raw};
                  return Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)),
                    child: Row(children: [
                      Container(width: 36, height: 36, decoration: BoxDecoration(color: _crudBlue.withOpacity(.12), borderRadius: BorderRadius.circular(9)), child: const Icon(Icons.data_object, color: _crudBlue, size: 18)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_title(row), style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w700)),
                        if (_subtitle(row).isNotEmpty) SelectableText(_subtitle(row), maxLines: 2, style: const TextStyle(color: _crudMuted, fontSize: 10)),
                      ])),
                      if (_kind == 'groups' && widget.isTenantAdmin && row['id'] != null)
                        IconButton(tooltip: 'Manage community child accounts', onPressed: () => _manageGroupChildren(row['id'].toString(), row), icon: const Icon(Icons.group_add_outlined, color: _crudBlue)),
                      if (_kind == 'watchlists' && widget.canManageWatchlists && row['id'] != null) ...[
                        IconButton(tooltip: 'Manage symbols', onPressed: () => _manageWatchlistSymbols(row['id'].toString(), row), icon: const Icon(Icons.list_alt, color: _crudMuted)),
                        IconButton(tooltip: 'Add symbol', onPressed: () => _addWatchlistSymbol(row['id'].toString()), icon: const Icon(Icons.add_chart, color: _crudBlue)),
                      ],
                      if (_kind == 'roles' && row['id'] != null && row['tenantId'] != null) IconButton(tooltip: 'Grant permission', onPressed: () => _grantRolePermission(row['id'].toString(), row), icon: const Icon(Icons.admin_panel_settings_outlined, color: _crudBlue)),
                      if (_canEdit && row['id'] != null && !(_kind == 'roles' && row['tenantId'] == null))
                        IconButton(tooltip: 'Edit', onPressed: () => _editor(existing: row), icon: const Icon(Icons.edit_outlined, color: _crudMuted)),
                      if (_canDelete && row['id'] != null && !(_kind == 'roles' && row['tenantId'] == null))
                        IconButton(tooltip: 'Delete', onPressed: () => _delete(row), icon: const Icon(Icons.delete_outline, color: _crudRed)),
                    ]),
                  );
                },
              )),
    ]),
  );
}
