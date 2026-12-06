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
  void initState() {
    super.initState();
    _mobileTabs = TabController(length: 3, vsync: this);
    _loadGroups();
  }

  @override
  void dispose() {
    _mobileTabs.dispose();
    super.dispose();
  }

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
        groups = list.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((g) => g['status'] == null || g['status'] == 'ACTIVE')
            .toList();
        if (selectedGroupId == null || !groups.any((g) => g['id']?.toString() == selectedGroupId)) {
          selectedGroupId = groups.isNotEmpty ? groups.first['id']?.toString() : null;
        }
        loadingGroups = false;
        groupError = null;
      });
    } catch (e) {
      if (mounted) setState(() { loadingGroups = false; groupError = e.toString(); });
    }
  }

  String get _selectedGroupName => groups
      .firstWhere((g) => g['id']?.toString() == selectedGroupId, orElse: () => {'name': 'Select group'})
      ['name']?.toString() ?? 'Select group';

  Widget _groupSelector(bool compact) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: EdgeInsets.fromLTRB(compact ? 12 : 18, 10, compact ? 12 : 18, 10),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: .48),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .55)),
      ),
      child: Row(children: [
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(color: cs.primary.withValues(alpha: .13), borderRadius: BorderRadius.circular(10)),
          child: Icon(Icons.hub_outlined, size: 18, color: cs.primary),
        ),
        const SizedBox(width: 11),
        if (!compact) ...[
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ACTIVE WORKSPACE', style: TextStyle(fontSize: 9, letterSpacing: .9, fontWeight: FontWeight.w900, color: Theme.of(context).hintColor)),
            const SizedBox(height: 2),
            const Text('Trading group', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(width: 18),
        ],
        Expanded(
          child: loadingGroups
              ? const LinearProgressIndicator(minHeight: 2)
              : groups.isEmpty
                  ? Text(groupError ?? 'Create a group and add broker accounts', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.orange))
                  : DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: groups.any((g) => g['id']?.toString() == selectedGroupId) ? selectedGroupId : null,
                        hint: const Text('Select trading group'),
                        items: groups.map((g) => DropdownMenuItem<String>(
                          value: g['id'].toString(),
                          child: Text('${g['name'] ?? g['groupCode'] ?? 'Trading group'}  ·  ${g['groupCode'] ?? ''}',
                              overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        )).toList(),
                        onChanged: (v) => setState(() => selectedGroupId = v),
                      ),
                    ),
        ),
        IconButton(onPressed: _loadGroups, icon: const Icon(Icons.refresh_rounded, size: 18), tooltip: 'Refresh groups'),
      ]),
    );
  }

  Widget _workspaceHeader(bool compact) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 12 : 20, 3, compact ? 12 : 20, 12),
      child: Row(children: [
        Container(
          width: 38, height: 38,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [cs.primary, cs.primary.withValues(alpha: .65)]),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.candlestick_chart_rounded, color: Colors.white, size: 21),
        ),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('NEXTRADE', style: TextStyle(fontSize: 9, letterSpacing: 1.7, fontWeight: FontWeight.w900, color: cs.primary)),
          const SizedBox(height: 2),
          Text(compact ? 'Trading terminal' : 'Professional trading workspace',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: -.2)),
        ])),
        if (!compact) ...[
          _infoPill(Icons.show_chart_rounded, selectedSymbol, cs.primary),
          const SizedBox(width: 8),
          _infoPill(Icons.account_tree_outlined, _selectedGroupName, cs.secondary),
        ] else
          _infoPill(Icons.show_chart_rounded, selectedSymbol, cs.primary),
      ]),
    );
  }

  Widget _infoPill(IconData icon, String label, Color color) => Container(
    constraints: const BoxConstraints(maxWidth: 190),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: color.withValues(alpha: .18)),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color))),
    ]),
  );

  Widget _watchlist() => WatchlistPanel(
    canTrade: false,
    onSymbolSelected: (symbol, exchange) => setState(() {
      selectedSymbol = symbol;
      selectedExchange = exchange;
    }),
  );

  Widget _chart() => ChartPanel(
    symbol: selectedSymbol,
    exchange: selectedExchange,
    canTrade: widget.canTrade,
    groupId: selectedGroupId,
  );

  Widget _activity() => ActivityPanel(groupId: selectedGroupId);

  Widget _mobileTerminal() => Column(children: [
    Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: TabBar(
        controller: _mobileTabs,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: .16),
          borderRadius: BorderRadius.circular(10),
        ),
        tabs: const [
          Tab(icon: Icon(Icons.view_list_rounded, size: 17), text: 'Watchlist'),
          Tab(icon: Icon(Icons.show_chart_rounded, size: 17), text: 'Chart'),
          Tab(icon: Icon(Icons.receipt_long_rounded, size: 17), text: 'Activity'),
        ],
        labelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
        unselectedLabelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
      ),
    ),
    Expanded(child: TabBarView(controller: _mobileTabs, children: [_watchlist(), _chart(), _activity()])),
  ]);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < 600;
      final mobile = width < 760;
      final desktop = width >= 1360;
      final tablet = width >= 760 && width < 1360;
      return Column(children: [
        _groupSelector(compact),
        _workspaceHeader(compact),
        const Divider(height: 1),
        Expanded(
          child: desktop
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: (width * .225).clamp(260.0, 340.0), child: _watchlist()),
                  const VerticalDivider(width: 1),
                  Expanded(child: _chart()),
                  const VerticalDivider(width: 1),
                  SizedBox(width: (width * .275).clamp(330.0, 410.0), child: _activity()),
                ])
              : tablet
                  ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(width: (width * .29).clamp(235.0, 315.0), child: _watchlist()),
                      const VerticalDivider(width: 1),
                      Expanded(child: Column(children: [
                        Expanded(flex: 6, child: _chart()),
                        const Divider(height: 1),
                        Expanded(flex: 4, child: _activity()),
                      ])),
                    ])
                  : mobile
                      ? _mobileTerminal()
                      : _mobileTerminal(),
        ),
      ]);
    });
  }
}
