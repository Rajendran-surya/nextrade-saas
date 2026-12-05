import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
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

class _TerminalPageState extends State<TerminalPage> with SingleTickerProviderStateMixin {
  String selectedSymbol = 'RELIANCE-EQ';
  String selectedExchange = 'NSE';
  String? selectedGroupId;
  List<Map<String, dynamic>> groups = [];
  bool loadingGroups = true;
  String? groupError;
  late final TabController _mobileTabs;

  @override
  void initState() { super.initState(); _mobileTabs = TabController(length: 3, vsync: this); _loadGroups(); }
  @override
  void dispose() { _mobileTabs.dispose(); super.dispose(); }

  dynamic _unwrap(dynamic value) {
    if (value is Response) return _unwrap(value.data);
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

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

  Widget _groupSelector(bool compact) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: EdgeInsets.fromLTRB(compact ? 10 : 16, 10, compact ? 10 : 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: .65), borderRadius: BorderRadius.circular(14), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .55))),
      child: Row(children: [
        Container(width: 34, height: 34, decoration: BoxDecoration(color: cs.primary.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)), child: Icon(Icons.hub_outlined, size: 18, color: cs.primary)),
        const SizedBox(width: 10),
        if (!compact) ...[
          const Text('TRADING GROUP', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
          const SizedBox(width: 14),
        ],
        Expanded(child: loadingGroups
          ? const LinearProgressIndicator()
          : groups.isEmpty
            ? Text(groupError ?? 'Create a trading group and add broker accounts', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.orange))
            : DropdownButtonHideUnderline(child: DropdownButton<String>(
                isExpanded: true,
                value: groups.any((g) => g['id']?.toString() == selectedGroupId) ? selectedGroupId : null,
                hint: const Text('Select trading group'),
                items: groups.map((g) => DropdownMenuItem<String>(value: g['id'].toString(), child: Text('${g['name'] ?? g['groupCode'] ?? 'Trading group'}  ·  ${g['groupCode'] ?? ''}', overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setState(() => selectedGroupId = v),
              ))),
        IconButton(onPressed: _loadGroups, icon: const Icon(Icons.refresh, size: 18), tooltip: 'Refresh groups'),
      ]),
    );
  }

  Widget _watchlist() => WatchlistPanel(
    canTrade: false,
    onSymbolSelected: (symbol, exchange) => setState(() { selectedSymbol = symbol; selectedExchange = exchange; }),
  );

  Widget _chart() => ChartPanel(symbol: selectedSymbol, exchange: selectedExchange, canTrade: widget.canTrade, groupId: selectedGroupId);
  Widget _activity() => ActivityPanel(groupId: selectedGroupId);

  Widget _mobileTerminal() => Column(children: [
    Material(
      color: Theme.of(context).colorScheme.surface,
      child: TabBar(
        controller: _mobileTabs,
        tabs: const [
          Tab(icon: Icon(Icons.view_list_outlined, size: 17), text: 'Watchlist'),
          Tab(icon: Icon(Icons.show_chart, size: 17), text: 'Chart'),
          Tab(icon: Icon(Icons.receipt_long_outlined, size: 17), text: 'Activity'),
        ],
        labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 11),
      ),
    ),
    Expanded(child: TabBarView(controller: _mobileTabs, children: [_watchlist(), _chart(), _activity()])),
  ]);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < 600;
      final desktop = width >= 1280;
      final tablet = width >= 900 && width < 1280;
      return Column(children: [
        _groupSelector(compact),
        if (!compact) Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
          child: Row(children: [
            const Text('TRADING TERMINAL', style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
            const SizedBox(width: 12),
            _marketBadge(),
            const Spacer(),
            Text(selectedSymbol, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
              child: Text(groups.firstWhere((g) => g['id']?.toString() == selectedGroupId, orElse: () => {'name': 'No group'})['name']?.toString() ?? 'No group', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: desktop
            ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(width: width * .235, child: _watchlist()),
                const VerticalDivider(width: 1),
                Expanded(flex: 5, child: _chart()),
                const VerticalDivider(width: 1),
                SizedBox(width: width * .285, child: _activity()),
              ])
            : tablet
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: width * .27, child: _watchlist()),
                  const VerticalDivider(width: 1),
                  Expanded(child: Column(children: [
                    Expanded(flex: 6, child: _chart()),
                    const Divider(height: 1),
                    Expanded(flex: 4, child: _activity()),
                  ])),
                ])
              : _mobileTerminal(),
        ),
      ]);
    });
  }

  Widget _marketBadge() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: Colors.green.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
    child: const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.circle, size: 7, color: Colors.green),
      SizedBox(width: 6),
      Text('MARKET DATA', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.green, letterSpacing: .6)),
    ]),
  );
}
