import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';

class ActivityPanel extends StatefulWidget {
  final String? groupId;
  final List<Map<String, dynamic>> groups;
  final String? selectedGroupId;
  final ValueChanged<String?>? onGroupSelected;
  final ValueListenable<int>? refreshSignal;
  final String? selectedAccountId;
  final ValueChanged<String?>? onAccountSelected;
  const ActivityPanel({super.key, required this.groupId, this.groups = const [], this.selectedGroupId, this.onGroupSelected, this.refreshSignal, this.selectedAccountId, this.onAccountSelected});
  @override
  State<ActivityPanel> createState() => _ActivityPanelState();
}

class _ActivityPanelState extends State<ActivityPanel> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _loading = true;
  bool _loadInFlight = false;
  bool _refreshPending = false;
  String? _error;
  List<dynamic> _orders = [];
  List<dynamic> _signals = [];
  List<dynamic> _accountSnapshots = [];
  String? _selectedAccountId;
  List<dynamic> _storedOrders = [];
  List<dynamic> _positions = [];
  List<dynamic> _holdings = [];
  List<dynamic> _trades = [];
  List<dynamic> _funds = [];
  List<dynamic> _executions = [];
  List<dynamic> _apiErrors = [];
  List<dynamic> _disconnectedAccounts = [];
  double _realizedPnl = 0;
  final ScrollController _activityVerticalScrollController = ScrollController();
  final ScrollController _activityHorizontalScrollController = ScrollController();

  @override
  void initState() { super.initState(); _selectedAccountId = widget.selectedAccountId; _tabController = TabController(length: 8, vsync: this); widget.refreshSignal?.addListener(_onRefreshSignal); _load(); }
  void _onRefreshSignal() {
    if (!mounted) return;
    _load(silent: true);
    // Broker order books can update a moment after the placement acknowledgement.
    Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) _load(silent: true);
    });
  }
  @override
  void didUpdateWidget(covariant ActivityPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final groupChanged = oldWidget.groupId != widget.groupId;
    final accountChanged = oldWidget.selectedAccountId != widget.selectedAccountId;
    if (groupChanged) _selectedAccountId = null;
    if (accountChanged) _selectedAccountId = widget.selectedAccountId;
    if (groupChanged) _load();
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      oldWidget.refreshSignal?.removeListener(_onRefreshSignal);
      widget.refreshSignal?.addListener(_onRefreshSignal);
    }
  }
  @override
  void dispose() { widget.refreshSignal?.removeListener(_onRefreshSignal); _tabController.dispose(); _activityVerticalScrollController.dispose(); _activityHorizontalScrollController.dispose(); super.dispose(); }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }
  List<dynamic> _list(dynamic value) => value is List ? value : value is Map && value['items'] is List ? value['items'] as List : <dynamic>[];

  Future<(dynamic, String?)> _safeGet(String path, {Map<String, dynamic>? query}) async {
    try {
      final response = await ApiClient.instance.get(path, queryParameters: query);
      return (_unwrap(response.data), null);
    } on DioException catch (error) {
      return (null, _message(error));
    } catch (error) {
      return (null, error.toString());
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (_loadInFlight) { _refreshPending = true; return; }
    if (mounted && !silent) setState(() { _loading = true; _error = null; });
    if (widget.groupId == null) {
      if (mounted) setState(() { _orders = []; _signals = []; _positions = []; _holdings = []; _trades = []; _funds = []; _executions = []; _loading = false; });
      return;
    }
    _loadInFlight = true;
    try {
      final results = await Future.wait([
        _safeGet('/api/v1/executions/live-activity', query: {'groupId': widget.groupId}),
        _safeGet('/api/v1/executions', query: {'groupId': widget.groupId}),
        _safeGet('/api/v1/executions/orders'),
        _safeGet('/api/v1/signals', query: {'groupId': widget.groupId}),
      ]);
      final live = results[0].$1;
      final execs = results[1].$1;
      final storedOrders = results[2].$1;
      final signals = results[3].$1;
      final requestErrors = <Map<String, dynamic>>[];
      const requestNames = ['Live broker activity', 'Executions', 'NexTrade order records', 'Community signals'];
      for (var i = 0; i < results.length; i++) {
        final message = results[i].$2;
        if (message != null) requestErrors.add({'api': requestNames[i], 'message': message});
      }
      if (!mounted) return;
      setState(() {
        _accountSnapshots = [
          ..._list(live is Map ? live['accounts'] : null),
          ..._list(live is Map ? live['disconnectedAccounts'] : null).whereType<Map>().map((a) => {
            ...Map<String, dynamic>.from(a),
            'accountId': a['id']?.toString(),
            'connected': false,
          }),
        ];
        if (_selectedAccountId != null && !_accountSnapshots.any((a) => a is Map && a['accountId']?.toString() == _selectedAccountId)) _selectedAccountId = null;
        _orders = _list(live is Map ? live['orders'] : null);
        _signals = _list(signals);
        _storedOrders = _list(storedOrders);
        _positions = _list(live is Map ? live['positions'] : null);
        _holdings = _list(live is Map ? live['holdings'] : null);
        _trades = _list(live is Map ? live['trades'] : null);
        _funds = _list(live is Map ? live['funds'] : null);
        _executions = _list(execs);
        _realizedPnl = (live is Map ? live['realizedPnl'] : 0) is num ? ((live is Map ? live['realizedPnl'] : 0) as num).toDouble() : 0;
        _apiErrors = [
          ..._list(live is Map ? live['apiErrors'] : null),
          ...requestErrors,
        ];
        _disconnectedAccounts = _list(live is Map ? live['disconnectedAccounts'] : null);
        _loading = false;
        _error = requestErrors.length == results.length
            ? 'Trading activity APIs are unavailable. Check the backend connection and try again.'
            : null;
      });
    } on DioException catch (error) {
      if (mounted) setState(() { _error = _message(error); _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    } finally {
      _loadInFlight = false;
      if (_refreshPending && mounted) {
        _refreshPending = false;
        _load(silent: true);
      }
    }
  }

  String _message(DioException error) {
    final body = error.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return error.message ?? 'Unable to load live broker activity';
  }
  List<dynamic> _forSelectedAccount(List<dynamic> rows) {
    // The community view is deliberately the default: it contains only rows
    // returned by the selected community's live-activity endpoint. A child
    // selection must match every supported broker-account identifier shape.
    if (_selectedAccountId == null) return rows;
    return rows.where((row) {
      if (row is! Map) return false;
      final account = row['brokerAccount'] is Map ? row['brokerAccount'] as Map : const <String, dynamic>{};
      final nested = row['account'] is Map ? row['account'] as Map : const <String, dynamic>{};
      return [row['accountId'], row['brokerAccountId'], account['id'], nested['id']]
          .any((id) => id?.toString() == _selectedAccountId);
    }).toList();
  }

  List<dynamic> _signalsForSelectedAccount() {
    return _signals.whereType<Map>().map((raw) {
      final signal = Map<String, dynamic>.from(raw);
      final allJobs = signal['executionJobs'] is List
          ? signal['executionJobs'] as List
          : <dynamic>[];
      // Child view must not expose execution jobs belonging to sibling accounts.
      final visibleJobs = _selectedAccountId == null
          ? allJobs
          : allJobs.where((job) => job is Map &&
              job['brokerAccountId']?.toString() == _selectedAccountId).toList();
      if (_selectedAccountId != null && visibleJobs.isEmpty) return null;
      final accountNames = visibleJobs.whereType<Map>()
          .map((job) => job['brokerAccount'] is Map
              ? (job['brokerAccount']['accountName'] ?? job['brokerAccount']['clientId'] ?? '').toString()
              : '')
          .where((name) => name.isNotEmpty).toSet().toList();
      return {
        ...signal,
        'executionJobs': visibleJobs,
        'accountName': _selectedAccountId == null
            ? (accountNames.isEmpty ? 'Community signal' : 'Community · ${accountNames.length} accounts')
            : accountNames.join(', '),
      };
    }).whereType<Map<String, dynamic>>().toList();
  }

  double get _selectedRealizedPnl {
    if (_selectedAccountId == null) return _realizedPnl;
    for (final account in _accountSnapshots.whereType<Map>()) {
      if (account['accountId']?.toString() == _selectedAccountId) {
        final value = account['realizedPnl'];
        return value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
      }
    }
    return 0;
  }

  String _value(dynamic value) => value == null ? '—' : value.toString();

  Widget _statusBadge(String status) {
    final normalized = status.toUpperCase();
    final color = const {'COMPLETE','COMPLETED','CONNECTED','AUTHENTICATED'}.contains(normalized)
        ? Colors.green
        : const {'REJECTED','FAILED','ERROR'}.contains(normalized)
            ? Colors.redAccent
            : const {'CANCELLED','DISCONNECTED','EXPIRED'}.contains(normalized)
                ? Colors.blueGrey
                : Colors.orange;
    return Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(18)),
      child: Text(status.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900)));
  }

  String _display(dynamic value) => value == null || value.toString().isEmpty ? '—' : value.toString();
  Widget _tableCell(dynamic value, {Color? color, bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text(_display(value), maxLines: 1, overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 10, fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
        color: color ?? Theme.of(context).colorScheme.onSurface)),
  );

  Map<String, dynamic>? _storedOrderFor(Map<String, dynamic> liveRow) {
    final brokerId = (liveRow['brokerOrderId'] ?? liveRow['orderId'] ?? '').toString();
    final accountId = (liveRow['accountId'] ?? '').toString();
    if (brokerId.isEmpty || accountId.isEmpty) return null;
    for (final raw in _storedOrders) {
      if (raw is Map && raw['brokerOrderId']?.toString() == brokerId && raw['brokerAccountId']?.toString() == accountId) {
        return Map<String, dynamic>.from(raw);
      }
    }
    return null;
  }

  void _showActionMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message), backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    ));
  }

  Future<void> _showBrokerResponse(dynamic response, {required String action}) async {
    if (!mounted) return;
    final payload = response is Map ? Map<String, dynamic>.from(response) : <String, dynamic>{'response': response};
    final brokerResponse = payload['brokerResponse'] ?? payload;
    final pretty = const JsonEncoder.withIndent('  ').convert(brokerResponse);
    final status = (payload['status'] ?? 'RESPONSE_RECEIVED').toString().toUpperCase();
    final failed = payload['success'] == false || const {'FAILED', 'REJECTED', 'ERROR'}.contains(status);
    final heading = failed ? '$action request failed' : '$action request sent';
    final detail = (payload['message'] ?? (failed ? 'The broker did not accept this request.' : 'Angel One returned a response for this order.')).toString();
    await showDialog<void>(context: context, barrierDismissible: false, builder: (dialogContext) => AlertDialog(
      title: Text('Angel One · $action order'),
      content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 950),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Transform.translate(
              offset: Offset(0, -28 * value),
              child: Transform.rotate(angle: -.18 * value, child: child),
            ),
            child: Icon(failed ? Icons.error_rounded : Icons.rocket_launch_rounded,
              size: 54, color: failed ? Colors.redAccent : const Color(0xFF168653)),
          ),
          const SizedBox(height: 4),
          Text(heading, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900,
              color: failed ? Colors.redAccent : const Color(0xFF168653))),
          const SizedBox(height: 8),
          Text(detail, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Container(width: double.infinity, padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('BROKER STATUS  ·  $status', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
              if (payload['brokerOrderId'] != null) ...[
                const SizedBox(height: 5),
                SelectableText('Broker order ID: ${payload['brokerOrderId']}'),
              ],
            ]),
          ),
          const SizedBox(height: 10),
          Text(failed
            ? 'Review the broker response below. Refresh the Order Book before taking another action.'
            : 'Request acknowledged by the API is not final confirmation. Refresh the Angel One Order Book to verify the modified/cancelled order.',
            style: const TextStyle(fontSize: 11)),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft,
            child: Text('RAW BROKER RESPONSE', style: TextStyle(fontSize: 10,
              fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurfaceVariant))),
          const SizedBox(height: 5),
          Container(width: double.infinity, padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(8)),
            child: SelectableText(pretty, style: const TextStyle(fontFamily: 'monospace', fontSize: 10))),
        ],
      ))),
      actions: [FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Done'))],
    ));
  }

  Future<void> _modifyOrder(Map<String, dynamic> liveRow, Map<String, dynamic>? stored) async {
    final quantity = TextEditingController(text: (liveRow['quantity'] ?? stored?['quantity'] ?? '').toString());
    final price = TextEditingController(text: (liveRow['price'] ?? stored?['price'] ?? '0').toString());
    final triggerPrice = TextEditingController(text: (liveRow['triggerPrice'] ?? liveRow['triggerprice'] ?? '0').toString());
    final currentType = (liveRow['orderType'] ?? liveRow['ordertype'] ?? 'LIMIT').toString().toUpperCase();
    final currentProduct = (liveRow['productType'] ?? liveRow['producttype'] ?? 'INTRADAY').toString().toUpperCase();
    final currentValidity = (liveRow['validity'] ?? liveRow['duration'] ?? 'DAY').toString().toUpperCase();
    String orderType = const {'MARKET','LIMIT','STOPLOSS_LIMIT','STOPLOSS_MARKET'}.contains(currentType) ? currentType : 'LIMIT';
    String productType = const {'INTRADAY','DELIVERY','CARRYFORWARD'}.contains(currentProduct) ? currentProduct : 'INTRADAY';
    String validity = const {'DAY','IOC'}.contains(currentValidity) ? currentValidity : 'DAY';
    final changes = await showDialog<Map<String, dynamic>>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
      title: const Text('Modify broker order'),
      content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Order ${liveRow['brokerOrderId'] ?? liveRow['orderId'] ?? stored?['brokerOrderId'] ?? ''} · ${liveRow['accountName'] ?? ''}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: orderType, decoration: const InputDecoration(labelText: 'Order type'), items: const [
          DropdownMenuItem(value: 'LIMIT', child: Text('LIMIT')), DropdownMenuItem(value: 'MARKET', child: Text('MARKET')),
          DropdownMenuItem(value: 'STOPLOSS_LIMIT', child: Text('STOPLOSS LIMIT')), DropdownMenuItem(value: 'STOPLOSS_MARKET', child: Text('STOPLOSS MARKET')),
        ], onChanged: (value) { if (value != null) refresh(() => orderType = value); }),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(value: productType, decoration: const InputDecoration(labelText: 'Product'), items: const [
          DropdownMenuItem(value: 'INTRADAY', child: Text('INTRADAY')), DropdownMenuItem(value: 'DELIVERY', child: Text('DELIVERY')),
          DropdownMenuItem(value: 'CARRYFORWARD', child: Text('CARRYFORWARD')),
        ], onChanged: (value) { if (value != null) refresh(() => productType = value); }),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(value: validity, decoration: const InputDecoration(labelText: 'Validity'), items: const [
          DropdownMenuItem(value: 'DAY', child: Text('DAY')), DropdownMenuItem(value: 'IOC', child: Text('IOC')),
        ], onChanged: (value) { if (value != null) refresh(() => validity = value); }),
        const SizedBox(height: 8),
        TextField(controller: quantity, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity')),
        const SizedBox(height: 8),
        TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Price (0 for market orders)')),
        const SizedBox(height: 8),
        TextField(controller: triggerPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Trigger price (0 if not applicable)')),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
        FilledButton(onPressed: () {
          final q = int.tryParse(quantity.text.trim());
          final p = double.tryParse(price.text.trim());
          final trigger = double.tryParse(triggerPrice.text.trim());
          if (q == null || q <= 0 || p == null || p < 0 || trigger == null || trigger < 0) return;
          Navigator.pop(dialogContext, {
            'quantity': q, 'price': orderType == 'MARKET' || orderType == 'STOPLOSS_MARKET' ? 0 : p,
            'triggerPrice': trigger, 'orderType': orderType,
            'productType': productType, 'validity': validity,
          });
        }, child: const Text('Send modify request')),
      ],
    )));
    quantity.dispose(); price.dispose(); triggerPrice.dispose();
    if (changes == null) return;
    try {
      final brokerOrderId = (liveRow['brokerOrderId'] ?? liveRow['orderId'] ?? stored?['brokerOrderId'] ?? '').toString();
      final accountId = (liveRow['accountId'] ?? liveRow['brokerAccountId'] ?? stored?['brokerAccountId'] ?? '').toString();
      if (brokerOrderId.isEmpty || accountId.isEmpty) throw StateError('The live order is missing its broker order ID or account ID.');
      final path = _selectedAccountId == null
          ? '/api/v1/executions/orders/group/${widget.groupId}/$accountId/$brokerOrderId'
          : '/api/v1/executions/orders/broker/$accountId/$brokerOrderId';
      if (_selectedAccountId == null && (stored == null || stored['jobId'] == null)) {
        throw StateError('This order is not linked to a community execution batch. Select the child account to modify it individually.');
      }
      final response = await ApiClient.instance.patch(path, data: changes);
      final body = _unwrap(response.data);
      await _showBrokerResponse(body, action: 'Modify');
      await _load(silent: true);
    } on DioException catch (e) { _showActionMessage(_message(e), error: true); }
    catch (e) { _showActionMessage(e.toString(), error: true); }
  }

  Future<void> _cancelOrder(Map<String, dynamic> liveRow, Map<String, dynamic>? stored) async {
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Cancel broker order?'),
      content: Text('Cancel ${liveRow['symbol'] ?? 'this order'} for ${liveRow['quantity'] ?? stored?['quantity']} units? The broker may reject cancellation if it has already filled.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep order')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), style: FilledButton.styleFrom(backgroundColor: Colors.redAccent), child: const Text('Cancel order'))],
    ));
    if (confirmed != true) return;
    try {
      final brokerOrderId = (liveRow['brokerOrderId'] ?? liveRow['orderId'] ?? stored?['brokerOrderId'] ?? '').toString();
      final accountId = (liveRow['accountId'] ?? liveRow['brokerAccountId'] ?? stored?['brokerAccountId'] ?? '').toString();
      if (_selectedAccountId == null && (stored == null || stored['jobId'] == null)) {
        throw StateError('This order is not linked to a community execution batch. Select the child account to cancel it individually.');
      }
      final path = _selectedAccountId == null
          ? '/api/v1/executions/orders/group/${widget.groupId}/$accountId/$brokerOrderId/cancel'
          : '/api/v1/executions/orders/broker/$accountId/$brokerOrderId/cancel';
      final response = await ApiClient.instance.post(path);
      final body = _unwrap(response.data);
      await _showBrokerResponse(body, action: 'Cancel');
      await _load(silent: true);
    } on DioException catch (e) { _showActionMessage(_message(e), error: true); }
    catch (e) { _showActionMessage(e.toString(), error: true); }
  }

  Future<void> _exitPosition(Map<String, dynamic> row) async {
    final quantityValue = row['quantity'];
    final quantity = quantityValue is num ? quantityValue.toDouble() : double.tryParse(quantityValue?.toString() ?? '') ?? 0;
    if (quantity == 0) { _showActionMessage('No open net quantity to exit', error: true); return; }
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Exit live broker position?'),
      content: Text('Send a market ${quantity > 0 ? 'SELL' : 'BUY'} order for ${quantity.abs().toStringAsFixed(0)} units of ${row['symbol'] ?? 'this position'}? This submits a real order to the broker.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Go back')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), style: FilledButton.styleFrom(backgroundColor: Colors.redAccent), child: const Text('Confirm exit'))],
    ));
    if (confirmed != true) return;
    try {
      final response = await ApiClient.instance.post('/api/v1/executions/positions/exit', data: {
        'brokerAccountId': row['accountId'], 'symbol': row['symbol'], 'exchange': row['exchange'],
      });
      final payload = _unwrap(response.data);
      final status = payload is Map ? (payload['status'] ?? 'BROKER_RESPONSE').toString() : 'BROKER_RESPONSE';
      final brokerId = payload is Map ? payload['brokerOrderId']?.toString() : null;
      _showActionMessage(brokerId == null ? 'Exit request response: $status. Verify the broker order book.' : 'Exit order acknowledged: $brokerId. This is not a fill confirmation.');
      await _load(silent: true);
    } on DioException catch (e) { _showActionMessage(_message(e), error: true); }
    catch (e) { _showActionMessage(e.toString(), error: true); }
  }

  Widget _rowActions(Map<String, dynamic> row, {required bool isOrder, required bool isPosition}) {
    final cs = Theme.of(context).colorScheme;
    if (isOrder) {
      final stored = _storedOrderFor(row);
      final status = (row['status'] ?? row['orderStatus'] ?? '').toString().toUpperCase();
      final brokerOrderId = (row['brokerOrderId'] ?? row['orderId'] ?? '').toString();
      final accountId = (row['accountId'] ?? row['brokerAccountId'] ?? '').toString();
      final eligible = const {'OPEN','PENDING','PARTIAL','TRIGGER PENDING'}.contains(status);
      final groupBatchUnavailable = _selectedAccountId == null && (stored == null || stored['jobId'] == null);
      if (brokerOrderId.isEmpty || accountId.isEmpty || !eligible || groupBatchUnavailable) {
        return Tooltip(message: brokerOrderId.isEmpty || accountId.isEmpty ? 'Broker order/account reference is unavailable' : groupBatchUnavailable ? 'Community-wide action requires an order linked to a NexTrade execution batch; select a child account for an individual action' : 'Only open or partially filled orders can be modified or cancelled',
          child: Icon(Icons.lock_outline_rounded, size: 15, color: Theme.of(context).hintColor));
      }
      return Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Modify live broker order', onPressed: () => _modifyOrder(row, stored), icon: Icon(Icons.edit_outlined, size: 16, color: cs.primary)),
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Cancel live broker order', onPressed: () => _cancelOrder(row, stored), icon: const Icon(Icons.cancel_outlined, size: 16, color: Colors.redAccent)),
      ]);
    }
    if (isPosition) return IconButton(visualDensity: VisualDensity.compact, tooltip: 'Exit position', onPressed: () => _exitPosition(row), icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.redAccent));
    return const SizedBox.shrink();
  }

  Widget _recordList(List<dynamic> rows, String emptyText, {bool isOrder = false, bool isPosition = false}) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.redAccent, fontSize: 11)));
    if (widget.groupId == null) return const Center(child: Text('Select a trade community'));
    if (rows.isEmpty) return Center(child: Text(emptyText,
      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)));
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, constraints) => Scrollbar(
        controller: _activityVerticalScrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
        controller: _activityVerticalScrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        child: Scrollbar(
          controller: _activityHorizontalScrollController,
          thumbVisibility: true,
          notificationPredicate: (notification) => notification.metrics.axis == Axis.horizontal,
          child: SingleChildScrollView(
          controller: _activityHorizontalScrollController,
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              horizontalMargin: 10,
              columnSpacing: 18,
              headingRowHeight: 34,
              dataRowMinHeight: 38,
              dataRowMaxHeight: 48,
              headingTextStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w900,
                letterSpacing: .35, color: Theme.of(context).colorScheme.onSurfaceVariant),
              columns: [
                const DataColumn(label: Text('ACTIONS')),
                const DataColumn(label: Text('ACCOUNT')),
                DataColumn(label: Text('BROKER')),
                DataColumn(label: Text('ORDER ID')),
                DataColumn(label: Text('SYMBOL')),
                DataColumn(label: Text('SIDE')),
                DataColumn(label: Text('PRODUCT')),
                DataColumn(label: Text('TYPE')),
                DataColumn(label: Text('QTY'), numeric: true),
                DataColumn(label: Text('PRICE'), numeric: true),
                DataColumn(label: Text('FILLED'), numeric: true),
                DataColumn(label: Text('AVG PRICE'), numeric: true),
                DataColumn(label: Text('LTP'), numeric: true),
                DataColumn(label: Text('P&L'), numeric: true),
                DataColumn(label: Text('STATUS')),
                DataColumn(label: Text('BROKER RESPONSE')),
                DataColumn(label: Text('TIME')),
              ],
              rows: rows.map((raw) {
                final row = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{'value': raw};
                final rawBroker = row['raw'] is Map ? row['raw'] as Map : const <String, dynamic>{};
                final side = (row['transactionType'] ?? row['side'] ?? rawBroker['transactiontype'] ?? '').toString().toUpperCase();
                final sideColor = side == 'BUY' ? Colors.green : side == 'SELL' ? Colors.redAccent : null;
                final status = (row['status'] ?? row['orderStatus'] ?? row['brokerStatus'] ?? rawBroker['orderstatus'] ?? rawBroker['status'] ?? '—').toString();
                final pnlValue = row['unrealizedPnl'] ?? row['pnl'] ?? row['realizedPnl'] ?? rawBroker['pnl'];
                final pnl = pnlValue is num ? pnlValue.toDouble() : double.tryParse(pnlValue?.toString() ?? '');
                final broker = row['brokerCode'] ?? row['brokerName'] ?? (row['broker'] is Map ? row['broker']['code'] : null);
                final orderId = row['brokerOrderId'] ?? row['orderId'] ?? row['brokerTradeId'] ?? rawBroker['orderid'] ?? rawBroker['tradeid'];
                final response = row['message'] ?? row['statusMessage'] ?? row['error'] ?? row['brokerStatus'] ?? rawBroker['text'] ?? rawBroker['rejectreason'];
                final time = row['placedAt'] ?? row['tradedAt'] ?? row['updatedAt'] ?? row['timestamp'] ?? rawBroker['updatetime'] ?? rawBroker['filltime'];
                final timeText = time == null ? '—' : time.toString().replaceFirst('T', ' ').split('.').first;
                final symbol = row['symbol'] ?? row['tradingsymbol'] ?? row['tradingSymbol'] ?? rawBroker['tradingsymbol'];
                final quantity = row['quantity'] ?? row['netqty'] ?? rawBroker['quantity'] ?? rawBroker['netqty'];
                final product = row['productType'] ?? row['producttype'] ?? rawBroker['producttype'];
                final orderType = row['orderType'] ?? row['ordertype'] ?? rawBroker['ordertype'];
                final price = row['price'] ?? row['averagePrice'] ?? row['averageprice'] ?? row['netPrice'] ?? rawBroker['price'] ?? rawBroker['averageprice'];
                final filled = row['filledQuantity'] ?? row['filledQty'] ?? row['filledshares'] ?? rawBroker['filledshares'];
                final averagePrice = row['averagePrice'] ?? row['averageprice'] ?? row['netPrice'] ?? rawBroker['averageprice'] ?? rawBroker['netprice'];
                return DataRow(cells: [
                  DataCell(_rowActions(row, isOrder: isOrder, isPosition: isPosition)),
                DataCell(_tableCell(row['accountName'] ?? row['clientId'], bold: true)),
                  DataCell(_tableCell(broker)),
                  DataCell(_tableCell(orderId)),
                  DataCell(_tableCell(symbol, bold: true)),
                  DataCell(_tableCell(side, color: sideColor, bold: true)),
                  DataCell(_tableCell(product)),
                  DataCell(_tableCell(orderType)),
                  DataCell(_tableCell(quantity)),
                  DataCell(_tableCell(price)),
                  DataCell(_tableCell(filled)),
                  DataCell(_tableCell(averagePrice)),
                  DataCell(_tableCell(row['ltp'])),
                  DataCell(_tableCell(pnl?.toStringAsFixed(2), color: pnl == null ? null : pnl >= 0 ? Colors.green : Colors.redAccent)),
                  DataCell(_statusBadge(status)),
                  DataCell(_tableCell(response)),
                  DataCell(_tableCell(timeText)),
                ]);
              }).toList(),
            ),
          ),
        ),
        ),
      )),
      ),
    );
  }

  Widget _pnlView() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: Colors.redAccent)));
    final visiblePositions = _forSelectedAccount(_positions);
    final visibleHoldings = _forSelectedAccount(_holdings);
    final visibleDisconnected = _selectedAccountId == null ? _disconnectedAccounts : _disconnectedAccounts.where((a) => a is Map && a['id']?.toString() == _selectedAccountId).toList();
    final visibleErrors = _selectedAccountId == null ? _apiErrors : _apiErrors.where((a) => a is Map && a['accountId']?.toString() == _selectedAccountId).toList();
    final realized = _selectedRealizedPnl;
    final positionPnl = visiblePositions.fold<double>(0, (sum, row) => sum + ((row is Map ? row['unrealizedPnl'] : 0) as num? ?? 0).toDouble());
    final holdingPnl = visibleHoldings.fold<double>(0, (sum, row) => sum + ((row is Map ? row['pnl'] : 0) as num? ?? 0).toDouble());
    final total = positionPnl + holdingPnl;
    final net = total + realized;
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
      Card(child: ListTile(
        title: Text(_selectedAccountId == null ? 'Community net P&L' : 'Selected account net P&L'),
        subtitle: const Text('Realized broker trades + current unrealized positions and holdings'),
        trailing: Text(net.toStringAsFixed(2), style: TextStyle(fontWeight: FontWeight.w900, color: net >= 0 ? Colors.green : Colors.red)),
      )),
      Card(child: ListTile(title: const Text('Realized P&L'), subtitle: const Text('Calculated from executed broker trade book'), trailing: Text(realized.toStringAsFixed(2), style: TextStyle(fontWeight: FontWeight.bold, color: realized >= 0 ? Colors.green : Colors.red)))),
      ListTile(title: const Text('Positions unrealized P&L'), trailing: Text(positionPnl.toStringAsFixed(2))),
      ListTile(title: const Text('Holdings unrealized P&L'), trailing: Text(holdingPnl.toStringAsFixed(2))),
      if (visibleDisconnected.isNotEmpty) ...[
        const Divider(),
        const Text('Broker accounts requiring login', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
        for (final item in visibleDisconnected.whereType<Map>()) ListTile(dense: true, title: Text(item['accountName']?.toString() ?? 'Broker account'), trailing: _statusBadge(item['authStatus']?.toString() ?? 'DISCONNECTED')),
      ],
      if (visibleErrors.isNotEmpty) ...[
        const Divider(),
        const Text('Broker API warnings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
        for (final item in visibleErrors.whereType<Map>()) ListTile(dense: true, title: Text('${item['accountName'] ?? 'Account'} · ${item['api'] ?? 'API'}'), subtitle: Text(item['message']?.toString() ?? 'Request failed', style: const TextStyle(fontSize: 11))),
      ],
    ]));
  }

  Widget _fundsView() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: Colors.redAccent)));
    final funds = _forSelectedAccount(_funds);
    if (funds.isEmpty) return const Center(child: Text('No live funds data available for this account'));
    return RefreshIndicator(onRefresh: _load, child: ListView(
      children: funds.map((raw) {
        final row = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
        return Card(child: ListTile(
          title: Text(row['accountName']?.toString() ?? 'Broker account'),
          subtitle: Text('Available cash: ${row['availableCash'] ?? '—'} · Margin used: ${row['marginUsed'] ?? '—'}'),
          trailing: Text('Available: ${row['marginAvailable'] ?? '—'}'),
        ));
      }).toList(),
    ));
  }

  Future<void> _openAccountPicker() async {
    final search = TextEditingController();
    String query = '';
    final selected = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) {
        final filtered = _accountSnapshots.whereType<Map>().where((account) {
          final q = query.trim().toLowerCase();
          if (q.isEmpty) return true;
          final name = (account['accountName'] ?? '').toString().toLowerCase();
          final clientId = (account['clientId'] ?? account['accountId'] ?? '').toString().toLowerCase();
          final broker = (account['brokerName'] ?? account['brokerCode'] ?? account['broker'] ?? '').toString().toLowerCase();
          final role = (account['accountRole'] ?? '').toString().toLowerCase();
          return name.contains(q) || clientId.contains(q) || broker.contains(q) || role.contains(q);
        }).toList();
        return AlertDialog(
          title: const Text('Choose broker account'),
          content: SizedBox(
            width: 420,
            height: 420,
            child: Column(children: [
              TextField(
                controller: search,
                autofocus: true,
                onChanged: (value) => refresh(() => query = value),
                decoration: InputDecoration(
                  hintText: 'Search account name, client ID or broker',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: query.isEmpty ? null : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () { search.clear(); refresh(() => query = ''); },
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(child: ListView.separated(
                itemCount: filtered.length + 1,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, index) {
                  if (index == 0) {
                    final active = _selectedAccountId == null;
                    return ListTile(
                      dense: true,
                      selected: active,
                      leading: const Icon(Icons.groups_2_outlined),
                      title: const Text('All accounts'),
                      subtitle: const Text('Show community-wide activity'),
                      trailing: active ? Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary) : null,
                      onTap: () => Navigator.of(dialogContext).pop('__ALL__'),
                    );
                  }
                  final account = filtered[index - 1];
                  final id = account['accountId']?.toString();
                  final active = id != null && id == _selectedAccountId;
                  final role = (account['accountRole'] ?? 'CHILD').toString().toUpperCase();
                  final name = (account['accountName'] ?? account['clientId'] ?? id ?? 'Broker account').toString();
                  final broker = (account['brokerName'] ?? account['brokerCode'] ?? account['broker'] ?? '').toString();
                  return ListTile(
                    dense: true,
                    selected: active,
                    leading: Icon(role == 'MASTER' ? Icons.workspace_premium_outlined : Icons.person_outline_rounded,
                      color: active ? Theme.of(context).colorScheme.primary : Theme.of(context).hintColor),
                    title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text([role, if (broker.isNotEmpty) broker, if (account['clientId'] != null) account['clientId'].toString()].join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: active ? Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary) : null,
                    onTap: id == null ? null : () => Navigator.of(dialogContext).pop(id),
                  );
                },
              )),
              if (filtered.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No matching broker accounts')),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Close'))],
        );
      }),
    );
    search.dispose();
    if (!mounted || selected == null) return;
    final next = selected == '__ALL__' ? null : selected;
    setState(() => _selectedAccountId = next);
    widget.onAccountSelected?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final warning = _apiErrors.isEmpty ? null : _apiErrors.first;
    final warningText = warning is Map
        ? [
            warning['api']?.toString(),
            warning['httpStatus'] == null ? null : 'HTTP ${warning['httpStatus']}',
            warning['errorCode'] == null ? null : 'Code ${warning['errorCode']}',
            warning['message']?.toString() ?? warning['error']?.toString(),
          ].whereType<String>().where((value) => value.isNotEmpty).join(' · ')
        : warning?.toString();
    return Column(children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: .075),
          border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.primary.withValues(alpha: .28))),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.account_tree_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            const Expanded(child: Text('COMMUNITY ACTIVITY', style: TextStyle(fontSize: 13, letterSpacing: .55, fontWeight: FontWeight.w900))),
            if (_loading) const Padding(padding: EdgeInsets.only(right: 8), child: SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5))),
            IconButton(onPressed: _loading ? null : () => _load(), tooltip: 'Refresh live activity', icon: const Icon(Icons.refresh, size: 18)),
          ]),
          const SizedBox(height: 7),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('COMMUNITY', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            PopupMenuButton<String>(
              tooltip: 'Select trade community',
              onSelected: (value) => widget.onGroupSelected?.call(value == '__ALL__' ? null : value),
              itemBuilder: (context) => [
                const PopupMenuItem<String>(value: '__ALL__', child: Text('No community selected')),
                ...widget.groups.map((group) => PopupMenuItem<String>(
                  value: group['id']?.toString() ?? '',
                  child: Text((group['name'] ?? 'Trade community').toString()),
                )),
              ],
              child: Container(
                constraints: const BoxConstraints(maxWidth: 240, minHeight: 34),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: .35)),
                  borderRadius: BorderRadius.circular(8),
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: .08),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.hub_outlined, size: 14),
                  const SizedBox(width: 6),
                  Flexible(child: Text(
                    (() { for (final g in widget.groups) { if (g['id']?.toString() == widget.selectedGroupId) return (g['name'] ?? 'Trade community').toString(); } return widget.selectedGroupId == null ? 'Select trade community' : 'Community ${widget.selectedGroupId}'; })(),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  )),
                  const Icon(Icons.arrow_drop_down, size: 17),
                ]),
              ),
            ),
            Text('ACCOUNT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            if (_accountSnapshots.isNotEmpty)
              OutlinedButton.icon(
                onPressed: _openAccountPicker,
                icon: const Icon(Icons.manage_search_rounded, size: 14),
                label: Text(
                  _selectedAccountId == null
                    ? 'All accounts'
                    : (() {
                        final account = _accountSnapshots.whereType<Map>().cast<Map>().firstWhere(
                          (a) => a['accountId']?.toString() == _selectedAccountId,
                          orElse: () => <String, dynamic>{},
                        );
                        return '${account['accountRole'] == 'MASTER' ? 'MASTER · ' : 'CHILD · '}${account['accountName'] ?? account['clientId'] ?? _selectedAccountId}';
                      })(),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.primary,
                  backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .08),
                  side: BorderSide(color: Theme.of(context).colorScheme.primary.withValues(alpha: .35)),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  minimumSize: const Size(0, 34),
                ),
              )
            else
              const Text('No broker accounts', style: TextStyle(fontSize: 11)),
          ]),
        ]),
      ),
      Material(
        color: Theme.of(context).colorScheme.surface,
        child: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          indicator: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: .13),
            borderRadius: BorderRadius.circular(8),
          ),
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
          unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          tabs: const [
        Tab(text: 'Signals'), Tab(text: 'Orders'), Tab(text: 'Positions'), Tab(text: 'Holdings'),
        Tab(text: 'Trades'), Tab(text: 'P&L'), Tab(text: 'Funds'), Tab(text: 'Execution'),
      ]),
      ),
      if (warningText != null) Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: .35),
        child: Row(children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: Theme.of(context).colorScheme.error),
          const SizedBox(width: 6),
          Expanded(child: InkWell(
            onTap: () => showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Broker API diagnostic'),
                content: SingleChildScrollView(child: SelectableText(
                  const JsonEncoder.withIndent('  ').convert(warning),
                  style: const TextStyle(fontSize: 11, height: 1.5),
                )),
                actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
              ),
            ),
            child: Text(warningText, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurface)),
          )),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 28, height: 24),
            padding: EdgeInsets.zero,
            tooltip: 'Refresh activity',
            onPressed: _loading ? null : () => _load(),
            icon: const Icon(Icons.refresh_rounded, size: 14),
          ),
        ]),
      ),
      Expanded(child: TabBarView(controller: _tabController, children: [
        _recordList(_signalsForSelectedAccount(), 'No signals for this group/account'),
        _recordList(_forSelectedAccount(_orders), 'No live broker orders for this account', isOrder: true),
        _recordList(_forSelectedAccount(_positions), 'No live positions for this account', isPosition: true),
        _recordList(_forSelectedAccount(_holdings), 'No holdings for this account'),
        _recordList(_forSelectedAccount(_trades), 'No executed trades for this account'),
        _pnlView(),
        _fundsView(),
        _recordList(_selectedAccountId == null ? _executions : _executions.where((row) => row is Map && (row['brokerAccountId']?.toString() == _selectedAccountId || row['accountId']?.toString() == _selectedAccountId)).toList(), 'No executions for this account'),
      ])),
    ]);
  }
}
