import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';

class ActivityPanel extends StatefulWidget {
  final String? groupId;
  const ActivityPanel({super.key, required this.groupId});
  @override
  State<ActivityPanel> createState() => _ActivityPanelState();
}

class _ActivityPanelState extends State<ActivityPanel> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _loading = true;
  String? _error;
  List<dynamic> _orders = [];
  List<dynamic> _positions = [];
  List<dynamic> _holdings = [];
  List<dynamic> _trades = [];
  List<dynamic> _funds = [];
  List<dynamic> _executions = [];

  @override
  void initState() { super.initState(); _tabController = TabController(length: 7, vsync: this); _load(); }
  @override
  void didUpdateWidget(covariant ActivityPanel oldWidget) { super.didUpdateWidget(oldWidget); if (oldWidget.groupId != widget.groupId) _load(); }
  @override
  void dispose() { _tabController.dispose(); super.dispose(); }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }
  List<dynamic> _list(dynamic value) => value is List ? value : <dynamic>[];

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    if (widget.groupId == null) {
      if (mounted) setState(() { _orders = []; _positions = []; _holdings = []; _trades = []; _funds = []; _executions = []; _loading = false; });
      return;
    }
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
        _loading = false;
      });
    } on DioException catch (error) {
      if (mounted) setState(() { _error = _message(error); _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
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

  Widget _recordList(List<dynamic> rows, String emptyText) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent, fontSize: 11)));
    if (widget.groupId == null) return const Center(child: Text('Select a trading group'));
    if (rows.isEmpty) return Center(child: Text(emptyText, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(), itemCount: rows.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final row = rows[index] is Map ? Map<String, dynamic>.from(rows[index]) : <String, dynamic>{'value': rows[index]};
          final title = row['symbol'] ?? row['tradingsymbol'] ?? row['accountName'] ?? row['brokerOrderId'] ?? row['id'] ?? 'Record';
          final detail = [
            if (row['accountName'] != null) row['accountName'],
            if (row['transactionType'] != null) row['transactionType'],
            if (row['side'] != null) row['side'],
            if (row['quantity'] != null) 'Qty ${row['quantity']}',
            if (row['price'] != null) 'Price ${row['price']}',
            if (row['ltp'] != null) 'LTP ${row['ltp']}',
            if (row['status'] != null) row['status'],
            if (row['exchange'] != null) row['exchange'],
          ].join(' · ');
          return ListTile(
            dense: true,
            title: Text(title.toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            subtitle: Text(detail.isEmpty ? '—' : detail, style: const TextStyle(fontSize: 10)),
            trailing: row['status']?.toString() == 'COMPLETED' ? const Icon(Icons.check_circle, color: Colors.green, size: 16) : null,
          );
        },
      ),
    );
  }

  Widget _pnlView() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: Colors.redAccent)));
    final positionPnl = _positions.fold<double>(0, (sum, row) => sum + ((row is Map ? row['unrealizedPnl'] : 0) as num? ?? 0).toDouble());
    final holdingPnl = _holdings.fold<double>(0, (sum, row) => sum + ((row is Map ? row['pnl'] : 0) as num? ?? 0).toDouble());
    final total = positionPnl + holdingPnl;
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
      Card(child: ListTile(
        title: const Text('Group unrealized P&L'),
        subtitle: const Text('Live broker positions + holdings'),
        trailing: Text(total.toStringAsFixed(2), style: TextStyle(fontWeight: FontWeight.bold, color: total >= 0 ? Colors.green : Colors.red)),
      )),
      ListTile(title: const Text('Positions P&L'), trailing: Text(positionPnl.toStringAsFixed(2))),
      ListTile(title: const Text('Holdings P&L'), trailing: Text(holdingPnl.toStringAsFixed(2))),
      const Padding(padding: EdgeInsets.all(8), child: Text('Realized P&L is available from broker trade-book reconciliation; it is not estimated from local paper records.')),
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
          IconButton(onPressed: _loading ? null : _load, tooltip: 'Refresh live activity', icon: const Icon(Icons.refresh, size: 18)),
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
