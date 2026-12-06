import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';

class ActivityPanel extends StatefulWidget {
  final String? groupId;
  final ValueListenable<int>? refreshSignal;
  const ActivityPanel({super.key, required this.groupId, this.refreshSignal});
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
  List<dynamic> _positions = [];
  List<dynamic> _holdings = [];
  List<dynamic> _trades = [];
  List<dynamic> _funds = [];
  List<dynamic> _executions = [];
  List<dynamic> _apiErrors = [];
  List<dynamic> _disconnectedAccounts = [];
  double _realizedPnl = 0;

  @override
  void initState() { super.initState(); _tabController = TabController(length: 7, vsync: this); widget.refreshSignal?.addListener(_onRefreshSignal); _load(); }
  void _onRefreshSignal() {
    if (!mounted) return;
    _load(silent: true);
    // Broker order books can update a moment after the placement acknowledgement.
    Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) _load(silent: true);
    });
  }
  @override
  void didUpdateWidget(covariant ActivityPanel oldWidget) { super.didUpdateWidget(oldWidget); if (oldWidget.groupId != widget.groupId) _load(); if (oldWidget.refreshSignal != widget.refreshSignal) { oldWidget.refreshSignal?.removeListener(_onRefreshSignal); widget.refreshSignal?.addListener(_onRefreshSignal); } }
  @override
  void dispose() { widget.refreshSignal?.removeListener(_onRefreshSignal); _tabController.dispose(); super.dispose(); }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }
  List<dynamic> _list(dynamic value) => value is List ? value : <dynamic>[];

  Future<void> _load({bool silent = false}) async {
    if (_loadInFlight) { _refreshPending = true; return; }
    if (mounted && !silent) setState(() { _loading = true; _error = null; });
    if (widget.groupId == null) {
      if (mounted) setState(() { _orders = []; _positions = []; _holdings = []; _trades = []; _funds = []; _executions = []; _loading = false; });
      return;
    }
    _loadInFlight = true;
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/api/v1/executions/live-activity', queryParameters: {'groupId': widget.groupId}),
        ApiClient.instance.get('/api/v1/executions', queryParameters: {'groupId': widget.groupId}),
      ]);
      final live = _unwrap(results[0].data);
      final execs = _unwrap(results[1].data);
      if (!mounted) return;
      setState(() {
        _orders = _list(live is Map ? live['orders'] : null);
        _positions = _list(live is Map ? live['positions'] : null);
        _holdings = _list(live is Map ? live['holdings'] : null);
        _trades = _list(live is Map ? live['trades'] : null);
        _funds = _list(live is Map ? live['funds'] : null);
        _executions = _list(execs);
        _realizedPnl = (live is Map ? live['realizedPnl'] : 0) is num ? ((live is Map ? live['realizedPnl'] : 0) as num).toDouble() : 0;
        _apiErrors = _list(live is Map ? live['apiErrors'] : null);
        _disconnectedAccounts = _list(live is Map ? live['disconnectedAccounts'] : null);
        _loading = false;
        _error = null;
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
      child: Text(status.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.w900)));
  }

  String _display(dynamic value) => value == null || value.toString().isEmpty ? '—' : value.toString();
  Widget _tableCell(dynamic value, {Color? color, bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text(_display(value), maxLines: 1, overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 10, fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
        color: color ?? Theme.of(context).colorScheme.onSurface)),
  );

  Widget _recordList(List<dynamic> rows, String emptyText) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.redAccent, fontSize: 11)));
    if (widget.groupId == null) return const Center(child: Text('Select a trading group'));
    if (rows.isEmpty) return Center(child: Text(emptyText,
      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)));
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              horizontalMargin: 10,
              columnSpacing: 18,
              headingRowHeight: 34,
              dataRowMinHeight: 38,
              dataRowMaxHeight: 48,
              headingTextStyle: TextStyle(fontSize: 9, fontWeight: FontWeight.w900,
                letterSpacing: .35, color: Theme.of(context).colorScheme.onSurfaceVariant),
              columns: const [
                DataColumn(label: Text('ACCOUNT')),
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
                final side = (row['transactionType'] ?? row['side'] ?? '').toString().toUpperCase();
                final sideColor = side == 'BUY' ? Colors.green : side == 'SELL' ? Colors.redAccent : null;
                final status = (row['status'] ?? row['brokerStatus'] ?? '—').toString();
                final pnlValue = row['unrealizedPnl'] ?? row['pnl'] ?? row['realizedPnl'];
                final pnl = pnlValue is num ? pnlValue.toDouble() : double.tryParse(pnlValue?.toString() ?? '');
                final broker = row['brokerCode'] ?? row['brokerName'] ?? (row['broker'] is Map ? row['broker']['code'] : null);
                final orderId = row['brokerOrderId'] ?? row['orderId'];
                final response = row['message'] ?? row['statusMessage'] ?? row['error'] ?? row['brokerStatus'];
                final time = row['placedAt'] ?? row['tradedAt'] ?? row['updatedAt'] ?? row['timestamp'];
                final timeText = time == null ? '—' : time.toString().replaceFirst('T', ' ').split('.').first;
                return DataRow(cells: [
                  DataCell(_tableCell(row['accountName'] ?? row['clientId'], bold: true)),
                  DataCell(_tableCell(broker)),
                  DataCell(_tableCell(orderId)),
                  DataCell(_tableCell(row['symbol'] ?? row['tradingsymbol'] ?? row['tradingSymbol'], bold: true)),
                  DataCell(_tableCell(side, color: sideColor, bold: true)),
                  DataCell(_tableCell(row['productType'] ?? row['producttype'])),
                  DataCell(_tableCell(row['orderType'] ?? row['ordertype'])),
                  DataCell(_tableCell(row['quantity'])),
                  DataCell(_tableCell(row['price'])),
                  DataCell(_tableCell(row['filledQuantity'] ?? row['filledQty'])),
                  DataCell(_tableCell(row['averagePrice'])),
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
      )),
    );
  }

  Widget _pnlView() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: Colors.redAccent)));
    final positionPnl = _positions.fold<double>(0, (sum, row) => sum + ((row is Map ? row['unrealizedPnl'] : 0) as num? ?? 0).toDouble());
    final holdingPnl = _holdings.fold<double>(0, (sum, row) => sum + ((row is Map ? row['pnl'] : 0) as num? ?? 0).toDouble());
    final total = positionPnl + holdingPnl;
    final net = total + _realizedPnl;
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
      Card(child: ListTile(
        title: const Text('Group net P&L'),
        subtitle: const Text('Realized broker trades + current unrealized positions and holdings'),
        trailing: Text(net.toStringAsFixed(2), style: TextStyle(fontWeight: FontWeight.w900, color: net >= 0 ? Colors.green : Colors.red)),
      )),
      Card(child: ListTile(title: const Text('Realized P&L'), subtitle: const Text('Calculated from executed broker trade book'), trailing: Text(_realizedPnl.toStringAsFixed(2), style: TextStyle(fontWeight: FontWeight.bold, color: _realizedPnl >= 0 ? Colors.green : Colors.red)))),
      ListTile(title: const Text('Positions unrealized P&L'), trailing: Text(positionPnl.toStringAsFixed(2))),
      ListTile(title: const Text('Holdings unrealized P&L'), trailing: Text(holdingPnl.toStringAsFixed(2))),
      if (_disconnectedAccounts.isNotEmpty) ...[
        const Divider(),
        const Text('Broker accounts requiring login', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
        for (final item in _disconnectedAccounts.whereType<Map>()) ListTile(dense: true, title: Text(item['accountName']?.toString() ?? 'Broker account'), trailing: _statusBadge(item['authStatus']?.toString() ?? 'DISCONNECTED')),
      ],
      if (_apiErrors.isNotEmpty) ...[
        const Divider(),
        const Text('Broker API warnings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
        for (final item in _apiErrors.whereType<Map>()) ListTile(dense: true, title: Text('${item['accountName'] ?? 'Account'} · ${item['api'] ?? 'API'}'), subtitle: Text(item['message']?.toString() ?? 'Request failed', style: const TextStyle(fontSize: 10))),
      ],
    ]));
  }

  Widget _fundsView() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: Colors.redAccent)));
    if (_funds.isEmpty) return const Center(child: Text('No live funds data available for connected accounts'));
    return RefreshIndicator(onRefresh: _load, child: ListView(
      children: _funds.map((raw) {
        final row = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
        return Card(child: ListTile(
          title: Text(row['accountName']?.toString() ?? 'Broker account'),
          subtitle: Text('Available cash: ${row['availableCash'] ?? '—'} · Margin used: ${row['marginUsed'] ?? '—'}'),
          trailing: Text('Available: ${row['marginAvailable'] ?? '—'}'),
        ));
      }).toList(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .35),
          border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .55))),
        ),
        child: Row(children: [
          const Icon(Icons.monitor_heart_outlined, size: 17),
          const SizedBox(width: 8),
          const Expanded(child: Text('GROUP ACTIVITY', style: TextStyle(fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w900))),
          if (_loading) const Padding(padding: EdgeInsets.only(right: 8), child: SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5))),
          IconButton(onPressed: _loading ? null : () => _load(), tooltip: 'Refresh live activity', icon: const Icon(Icons.refresh, size: 18)),
        ]),
      ),
      Material(
        color: Theme.of(context).colorScheme.surface,
        child: TabBar(controller: _tabController, isScrollable: true, tabAlignment: TabAlignment.start, tabs: const [
        Tab(text: 'Orders'), Tab(text: 'Positions'), Tab(text: 'Holdings'),
        Tab(text: 'Trades'), Tab(text: 'P&L'), Tab(text: 'Funds'), Tab(text: 'Execution'),
      ]),
      ),
      Expanded(child: TabBarView(controller: _tabController, children: [
        _recordList(_orders, 'No live broker orders'),
        _recordList(_positions, 'No live positions'),
        _recordList(_holdings, 'No holdings'),
        _recordList(_trades, 'No executed trades'),
        _pnlView(),
        _fundsView(),
        _recordList(_executions, 'No group executions yet'),
      ])),
    ]);
  }
}
