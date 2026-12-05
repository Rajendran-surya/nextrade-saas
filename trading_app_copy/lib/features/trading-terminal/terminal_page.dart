import 'package:dio/dio.dart';\nimport 'package:flutter/material.dart';
import '../../core/api/trading_service.dart';
import '../watchlists/watchlist_panel.dart';
import 'chart_panel.dart';
import 'activity_panel.dart';

class TerminalPage extends StatefulWidget {
  final bool canTrade;
  const TerminalPage({super.key, this.canTrade = false});
  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends State<TerminalPage> {
  String selectedSymbol = 'RELIANCE-EQ';
  String selectedExchange = 'NSE';
  String? selectedGroupId;
  List<Map<String, dynamic>> groups = [];
  bool loadingGroups = true;
  String? groupError;

  dynamic _unwrap(dynamic value) {\n    if (value is Response) return _unwrap(value.data);\n    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);\n    return value;\n  }

  @override
  void initState() { super.initState(); _loadGroups(); }

  Future<void> _loadGroups() async {
    try {
      final response = await TradingService().getGroups();
      final raw = _unwrap(response);
      final list = raw is List ? raw : <dynamic>[];
      if (!mounted) return;
      setState(() {
        groups = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).where((g) => g['status'] == null || g['status'] == 'ACTIVE').toList();
        selectedGroupId ??= groups.isNotEmpty ? groups.first['id']?.toString() : null;
        loadingGroups = false;
        groupError = null;
      });
    } catch (e) {
      if (mounted) setState(() { loadingGroups = false; groupError = e.toString(); });
    }
  }

  Widget _groupSelector() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    child: Row(children: [
      const Icon(Icons.account_tree, size: 18),
      const SizedBox(width: 8),
      const Text('Trading group', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(width: 12),
      Expanded(child: loadingGroups
        ? const LinearProgressIndicator()
        : groups.isEmpty
          ? Text(groupError ?? 'Create a trading group and add broker accounts', style: const TextStyle(fontSize: 12, color: Colors.orange))
          : DropdownButton<String>(
              isExpanded: true,
              value: groups.any((g) => g['id']?.toString() == selectedGroupId) ? selectedGroupId : null,
              hint: const Text('Select group'),
              items: groups.map((g) => DropdownMenuItem<String>(
                value: g['id'].toString(),
                child: Text('${g['name'] ?? g['groupCode'] ?? 'Trading group'} · ${g['groupCode'] ?? ''}', overflow: TextOverflow.ellipsis),
              )).toList(),
              onChanged: (v) => setState(() => selectedGroupId = v),
            )),
      IconButton(onPressed: _loadGroups, icon: const Icon(Icons.refresh, size: 18), tooltip: 'Refresh groups'),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _groupSelector(),
      const Divider(height: 1),
      Expanded(child: LayoutBuilder(builder: (context, constraints) {
        final isWide = constraints.maxWidth > 900;
        if (isWide) {
          return Row(children: [
            SizedBox(width: 300, child: WatchlistPanel(
              canTrade: false,
              onSymbolSelected: (symbol, exchange) => setState(() { selectedSymbol = symbol; selectedExchange = exchange; }),
            )),
            Expanded(flex: 2, child: ChartPanel(
              symbol: selectedSymbol, exchange: selectedExchange, canTrade: widget.canTrade, groupId: selectedGroupId,
            )),
            SizedBox(width: 340, child: ActivityPanel(groupId: selectedGroupId)),
          ]);
        }
        return Column(children: [
          Expanded(child: WatchlistPanel(
            canTrade: false,
            onSymbolSelected: (symbol, exchange) => setState(() { selectedSymbol = symbol; selectedExchange = exchange; }),
          )),
          Expanded(flex: 2, child: ChartPanel(
            symbol: selectedSymbol, exchange: selectedExchange, canTrade: widget.canTrade, groupId: selectedGroupId,
          )),
          Expanded(child: ActivityPanel(groupId: selectedGroupId)),
        ]);
      })),
    ]);
  }
}
