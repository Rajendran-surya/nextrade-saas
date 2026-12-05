import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';

class ActivityPanel extends StatefulWidget {
  const ActivityPanel({super.key});
  @override
  State<ActivityPanel> createState() => _ActivityPanelState();
}

class _ActivityPanelState extends State<ActivityPanel> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _loading = true;
  String? _error;
  List<dynamic> _orders = [];
  List<dynamic> _positions = [];
  List<dynamic> _executions = [];
  Map<String, dynamic> _pnl = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  List<dynamic> _asList(dynamic value) {
    final data = _unwrap(value);
    return data is List ? data : <dynamic>[];
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/api/v1/executions/orders'),
        ApiClient.instance.get('/api/v1/executions/positions'),
        ApiClient.instance.get('/api/v1/executions/pnl'),
        ApiClient.instance.get('/api/v1/executions'),
      ]);
      final pnlData = _unwrap(results[2].data);
      if (mounted) setState(() {
        _orders = _asList(results[0].data);
        _positions = _asList(results[1].data);
        _pnl = pnlData is Map ? Map<String, dynamic>.from(pnlData) : {};
        _executions = _asList(results[3].data);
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
    return error.message ?? 'Unable to load trading activity';
  }

  String _value(dynamic value) => value == null ? '—' : value.toString();

  Widget _recordList(List<dynamic> rows, String emptyText) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent, fontSize: 11)));
    if (rows.isEmpty) return Center(child: Text(emptyText, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: rows.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final row = rows[index] is Map ? Map<String, dynamic>.from(rows[index]) : <String, dynamic>{'value': rows[index]};
          final signal = row['signal'] is Map ? row['signal']['symbol'] : null;
          final title = row['symbol'] ?? signal ?? row['id'] ?? 'Record';
          final detail = [
            if (row['side'] != null) row['side'],
            if (row['quantity'] != null) 'Qty ${row['quantity']}',
            if (row['price'] != null) 'Price ${row['price']}',
            if (row['status'] != null) row['status'],
            if (row['exchange'] != null) row['exchange'],
          ].join(' · ');
          return ListTile(
            dense: true,
            title: Text(title.toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            subtitle: Text(detail.isEmpty ? 'Created ${_value(row['createdAt'])}' : detail, style: const TextStyle(fontSize: 10)),
            trailing: row['status']?.toString() == 'PAPER_FILLED' ? const Icon(Icons.check_circle, color: Colors.green, size: 16) : null,
          );
        },
      ),
    );
  }

  Widget _pnlView() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!, style: const TextStyle(color: Colors.redAccent)));
    final realized = _pnl['realizedPnl'] ?? 0;
    final open = _pnl['openPositions'] is List ? _pnl['openPositions'] as List : <dynamic>[];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: ListTile(
          title: const Text('Realized P&L'),
          subtitle: const Text('Calculated from persisted paper trades'),
          trailing: Text(_value(realized), style: TextStyle(fontWeight: FontWeight.bold, color: (double.tryParse(realized.toString()) ?? 0) >= 0 ? Colors.green : Colors.red)),
        )),
        const Padding(padding: EdgeInsets.all(8), child: Text('Open positions', style: TextStyle(fontWeight: FontWeight.bold))),
        ...open.map((raw) {
          final row = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
          return ListTile(
            dense: true,
            title: Text('${row['symbol'] ?? 'Instrument'}'),
            subtitle: Text('${row['exchange'] ?? ''} · Qty ${row['quantity'] ?? 0}'),
            trailing: Text('Avg ${row['averagePrice'] ?? '—'}'),
          );
        }),
        if (open.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No open positions', textAlign: TextAlign.center)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('Trading activity', style: TextStyle(fontWeight: FontWeight.bold))),
        const Spacer(),
        IconButton(onPressed: _loading ? null : _load, tooltip: 'Refresh activity', icon: const Icon(Icons.refresh, size: 18)),
      ]),
      TabBar(
        controller: _tabController,
        isScrollable: true,
        tabs: const [
          Tab(text: 'Orders'), Tab(text: 'Positions'), Tab(text: 'Holdings'),
          Tab(text: 'Trades'), Tab(text: 'P&L'), Tab(text: 'Execution'),
        ],
      ),
      Expanded(child: TabBarView(
        controller: _tabController,
        children: [
          _recordList(_orders, 'No orders yet'),
          _recordList(_positions, 'No open positions'),
          _recordList(_positions, 'No holdings yet'),
          _recordList(_orders.where((row) => row is Map && row['status'] == 'PAPER_FILLED').toList(), 'No completed paper trades'),
          _pnlView(),
          _recordList(_executions, 'No signal executions yet'),
        ],
      )),
    ]);
  }
}
