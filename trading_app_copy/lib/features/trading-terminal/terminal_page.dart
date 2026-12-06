import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/trading_service.dart';
import '../broker-accounts/broker_account_list_page.dart';
import '../watchlists/watchlist_panel.dart';
import 'chart_panel.dart';
import 'activity_panel.dart';
import 'index_ticker.dart';

const _terminalBg = Color(0xFF080E19);
const _terminalPanel = Color(0xFF101A2B);
const _terminalLine = Color(0xFF23334B);
const _terminalMuted = Color(0xFF8FA2BD);
const _terminalBlue = Color(0xFF5B91FF);
const _terminalGold = Color(0xFFD9B56F);
const _terminalGreen = Color(0xFF31C99A);
const _terminalRed = Color(0xFFFF7185);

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
  final ValueNotifier<int> _activityRefresh = ValueNotifier<int>(0);
  Axis _workspaceAxis = Axis.horizontal;
  final List<double> _panelFlex = [0.40, 0.20, 0.40];

  void _resizePanels(int divider, double delta, double extent) {
    if (extent <= 0) return;
    final change = delta / extent;
    final left = _panelFlex[divider] + change;
    final right = _panelFlex[divider + 1] - change;
    if (left < 0.14 || right < 0.14) return;
    setState(() {
      _panelFlex[divider] = left;
      _panelFlex[divider + 1] = right;
    });
  }

  @override
  void initState() {
    super.initState();
    _mobileTabs = TabController(length: 3, vsync: this);
    _loadGroups();
  }

  @override
  void dispose() {
    _mobileTabs.dispose();
    _activityRefresh.dispose();
    super.dispose();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Response) return _unwrap(value.data);
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _loadGroups() async {
    if (mounted) setState(() => loadingGroups = true);
    try {
      final raw = _unwrap(await TradingService().getGroups());
      final list = raw is List ? raw : <dynamic>[];
      if (!mounted) return;
      setState(() {
        groups = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e))
            .where((g) => g['status'] == null || g['status'] == 'ACTIVE').toList();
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

  Map<String, dynamic>? get _selectedGroup {
    for (final group in groups) {
      if (group['id']?.toString() == selectedGroupId) return group;
    }
    return null;
  }

  List<Map<String, dynamic>> get _groupBrokerAccounts {
    final group = _selectedGroup;
    if (group == null) return [];
    final result = <Map<String, dynamic>>[];
    final master = group['masterAccount'];
    if (master is Map) result.add({...Map<String, dynamic>.from(master), 'groupRole': 'MASTER'});
    final children = group['groupAccounts'];
    if (children is List) {
      for (final link in children.whereType<Map>()) {
        final account = link['brokerAccount'];
        if (account is Map) result.add({...Map<String, dynamic>.from(account), 'groupRole': link['isMaster'] == true ? 'MASTER' : 'CHILD'});
      }
    }
    return result;
  }

  bool _isConnected(Map<String, dynamic> account) {
    if (account['authStatus'] != 'AUTHENTICATED' ||
        account['connectionStatus'] != 'CONNECTED' ||
        account['accountStatus'] != 'ACTIVE') return false;
    final rawLogin = account['lastLoginAt'];
    if (rawLogin == null) return false;
    final lastLogin = DateTime.tryParse(rawLogin.toString())?.toLocal();
    if (lastLogin == null) return false;
    final now = DateTime.now();
    // SmartAPI sessions end at midnight; do not show yesterday's session as online.
    return lastLogin.year == now.year && lastLogin.month == now.month && lastLogin.day == now.day;
  }

  int get _connectedCount => _groupBrokerAccounts.where(_isConnected).length;
  String get _selectedGroupName => (_selectedGroup?['name'] ?? 'Select trading group').toString();

  Future<void> _openBrokerLogin() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrokerAccountListPage()));
    _loadGroups();
  }

  Widget _groupSelector(bool compact) {
    final selector = Container(
      margin: EdgeInsets.fromLTRB(compact ? 12 : 20, 12, compact ? 12 : 20, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _terminalLine),
      ),
      child: Row(children: [
        Container(width: 38, height: 38,
          decoration: BoxDecoration(color: _terminalBlue.withValues(alpha: .13), borderRadius: BorderRadius.circular(11)),
          child: const Icon(Icons.hub_rounded, color: _terminalBlue, size: 19)),
        const SizedBox(width: 12),
        if (!compact) ...[
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ACTIVE WORKSPACE', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
            SizedBox(height: 3),
            Text('Trading group', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(width: 18),
        ],
        Expanded(child: loadingGroups
          ? const LinearProgressIndicator(minHeight: 2)
          : groups.isEmpty
            ? Text(groupError ?? 'Create a trading group to start', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _terminalGold, fontSize: 11))
            : DropdownButtonHideUnderline(child: DropdownButton<String>(
                isExpanded: true,
                value: groups.any((g) => g['id']?.toString() == selectedGroupId) ? selectedGroupId : null,
                dropdownColor: Theme.of(context).colorScheme.surface,
                hint: const Text('Select trading group', style: TextStyle(color: _terminalMuted)),
                items: groups.map((g) => DropdownMenuItem<String>(
                  value: g['id'].toString(),
                  child: Text('${g['name'] ?? g['groupCode'] ?? 'Trading group'}  ·  ${g['groupCode'] ?? ''}',
                    overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w700)),
                )).toList(),
                onChanged: (value) => setState(() => selectedGroupId = value),
              ))),
        IconButton(onPressed: _loadGroups, tooltip: 'Refresh groups', icon: const Icon(Icons.refresh_rounded, color: _terminalMuted, size: 19)),
      ]),
    );
    if (compact) return selector;
    return Align(alignment: Alignment.centerLeft, child: SizedBox(width: MediaQuery.sizeOf(context).width * (4 / 12), child: selector));
  }

  Widget _brokerStatusStrip(bool compact) {
    final accounts = _groupBrokerAccounts;
    final children = accounts.where((a) => a['groupRole'] != 'MASTER').toList();
    final master = accounts.where((a) => a['groupRole'] == 'MASTER').toList();
    final connected = _connectedCount;
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 42,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65))),
      child: Row(children: [
        Icon(Icons.account_tree_outlined, size: 15, color: cs.primary),
        const SizedBox(width: 8),
        Text('MASTER', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Theme.of(context).hintColor)),
        const SizedBox(width: 6),
        Flexible(child: Text(master.isEmpty ? '—' : (master.first['accountName'] ?? master.first['clientId'] ?? 'Master').toString(),
          overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cs.onSurface))),
        const SizedBox(width: 14),
        Container(width: 1, height: 18, color: Theme.of(context).dividerColor),
        const SizedBox(width: 14),
        Text('CHILD ACCOUNTS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Theme.of(context).hintColor)),
        const SizedBox(width: 7),
        Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(color: cs.primary.withValues(alpha: .12), borderRadius: BorderRadius.circular(5)),
          child: Text('${children.length}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: cs.primary))),
        const SizedBox(width: 8),
        Expanded(child: Text(children.map((a) => (a['accountName'] ?? a['clientId'] ?? 'Account').toString()).join('  ·  '),
          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant))),
        const SizedBox(width: 10),
        Icon(Icons.circle, size: 7, color: accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold),
        const SizedBox(width: 5),
        Text('$connected/${accounts.length} ONLINE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900,
          color: accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold)),
        const SizedBox(width: 6),
        IconButton(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          onPressed: _openBrokerLogin, tooltip: 'Broker accounts', icon: Icon(Icons.manage_accounts_outlined, size: 16, color: cs.primary)),
      ]),
    );
  }

  Widget _terminalTitle(bool compact) => Padding(
    padding: EdgeInsets.fromLTRB(compact ? 14 : 22, 4, compact ? 14 : 22, 13),
    child: Row(children: [
      Container(width: 40, height: 40, decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [_terminalBlue, Color(0xFF8068D8)]), borderRadius: BorderRadius.circular(12)),
        child: const Icon(Icons.candlestick_chart_rounded, color: Colors.white, size: 22)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('NEXTRADE  /  PRO TERMINAL', style: TextStyle(color: _terminalBlue, fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.w900)),
        SizedBox(height: 3),
        Text('Market execution workspace', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: -.2)),
      ])),
      if (!compact) ...[
        _marketPill(Icons.show_chart_rounded, selectedSymbol, _terminalBlue),
        const SizedBox(width: 8),
        _marketPill(Icons.account_tree_rounded, _selectedGroupName, _terminalGold),
      ],
    ]),
  );

  Widget _marketPill(IconData icon, String label, Color color) => Container(
    constraints: const BoxConstraints(maxWidth: 185),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(30), border: Border.all(color: color.withValues(alpha: .2))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: color), const SizedBox(width: 6),
      Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800))),
    ]),
  );

  Widget _terminalHeader(bool compact) {
    final accounts = _groupBrokerAccounts;
    final children = accounts.where((a) => a['groupRole'] != 'MASTER').toList();
    final master = accounts.where((a) => a['groupRole'] == 'MASTER').toList();
    final connected = _connectedCount;
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 54,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .7)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        Icon(Icons.account_tree_outlined, size: 16, color: cs.primary),
        const SizedBox(width: 9),
        Expanded(flex: compact ? 5 : 4, child: loadingGroups
          ? const LinearProgressIndicator(minHeight: 2)
          : groups.isEmpty
            ? Text(groupError ?? 'No trading groups', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11))
            : DropdownButtonHideUnderline(child: DropdownButton<String>(
                isExpanded: true,
                value: groups.any((g) => g['id']?.toString() == selectedGroupId) ? selectedGroupId : null,
                dropdownColor: cs.surface,
                hint: const Text('Select group', style: TextStyle(fontSize: 11)),
                items: groups.map((g) => DropdownMenuItem<String>(
                  value: g['id'].toString(),
                  child: Text(g['name']?.toString() ?? 'Trading group',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface)),
                )).toList(),
                onChanged: (value) => setState(() => selectedGroupId = value),
              ))),
        const SizedBox(width: 12),
        Container(width: 1, height: 25, color: Theme.of(context).dividerColor),
        const SizedBox(width: 12),
        Expanded(flex: compact ? 6 : 7, child: Row(children: [
          if (!compact) ...[
            Icon(Icons.workspace_premium_outlined, size: 15, color: _terminalGold),
            const SizedBox(width: 5),
            Flexible(child: Text(master.isEmpty ? 'Master: —' :
              'Master: ${(master.first['accountName'] ?? master.first['clientId'] ?? 'Master').toString()}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600))),
            const SizedBox(width: 12),
          ],
          Icon(Icons.groups_2_outlined, size: 15, color: cs.primary),
          const SizedBox(width: 5),
          Text('${children.length} CHILD', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
          if (!compact) ...[
            const SizedBox(width: 7),
            Expanded(child: Text(children.map((a) => (a['accountName'] ?? a['clientId'] ?? 'Account').toString()).join(' · '),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant))),
          ] else const Spacer(),
          Icon(Icons.circle, size: 7, color: accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold),
          const SizedBox(width: 5),
          Text('$connected/${accounts.length}', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900,
            color: accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold)),
        ])),
        const SizedBox(width: 6),
        if (!compact) ...[
          const SizedBox(width: 8),
          Tooltip(message: 'Horizontal panels', child: IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _workspaceAxis = Axis.horizontal),
            icon: Icon(Icons.view_column_rounded, size: 18,
              color: _workspaceAxis == Axis.horizontal ? cs.primary : cs.onSurfaceVariant),
          )),
          Tooltip(message: 'Vertical panels', child: IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _workspaceAxis = Axis.vertical),
            icon: Icon(Icons.view_agenda_rounded, size: 18,
              color: _workspaceAxis == Axis.vertical ? cs.primary : cs.onSurfaceVariant),
          )),
        ],
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Refresh groups',
          onPressed: _loadGroups, icon: const Icon(Icons.refresh_rounded, size: 17)),
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Broker connections',
          onPressed: _openBrokerLogin, icon: Icon(Icons.link_rounded, size: 17, color: cs.primary)),
      ]),
    );
  }

  Widget _watchlist() => WatchlistPanel(canTrade: false, onSymbolSelected: (symbol, exchange) => setState(() {
    selectedSymbol = symbol; selectedExchange = exchange;
  }));

  Widget _chart() => ChartPanel(symbol: selectedSymbol, exchange: selectedExchange, canTrade: widget.canTrade, groupId: selectedGroupId, onOrderSubmitted: () => _activityRefresh.value++);
  Widget _activity() => ActivityPanel(groupId: selectedGroupId, refreshSignal: _activityRefresh);

  Widget _mobileTerminal() => Column(children: [
    Container(margin: const EdgeInsets.fromLTRB(12, 0, 12, 9), padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(13), border: Border.all(color: Theme.of(context).dividerColor)),
      child: TabBar(controller: _mobileTabs, dividerColor: Colors.transparent, indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(color: _terminalBlue.withValues(alpha: .17), borderRadius: BorderRadius.circular(9)),
        tabs: const [Tab(icon: Icon(Icons.view_list_rounded, size: 17), text: 'Watchlist'), Tab(icon: Icon(Icons.show_chart_rounded, size: 17), text: 'Chart'), Tab(icon: Icon(Icons.receipt_long_rounded, size: 17), text: 'Activity')],
        labelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800), unselectedLabelStyle: const TextStyle(fontSize: 10)),
    ),
    Expanded(child: TabBarView(controller: _mobileTabs, children: [_watchlist(), _chart(), _activity()])),
  ]);

  Widget _workspaceDivider(int index, Axis axis, double extent) {
    final horizontal = axis == Axis.horizontal;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanUpdate: (details) => _resizePanels(
        index,
        horizontal ? details.delta.dx : details.delta.dy,
        extent,
      ),
      child: MouseRegion(
        cursor: horizontal ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow,
        child: SizedBox(
          width: horizontal ? 9 : double.infinity,
          height: horizontal ? double.infinity : 9,
          child: Center(
            child: Container(
              width: horizontal ? 2 : 34,
              height: horizontal ? 34 : 2,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _workspace(double width, double height) {
    final panes = [_watchlist(), _chart(), _activity()];
    final flex = _panelFlex.map((v) => (v * 1000).round().clamp(1, 1000).toInt()).toList();
    if (_workspaceAxis == Axis.horizontal) {
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(flex: flex[0], child: panes[0]),
        _workspaceDivider(0, Axis.horizontal, width),
        Expanded(flex: flex[1], child: panes[1]),
        _workspaceDivider(1, Axis.horizontal, width),
        Expanded(flex: flex[2], child: panes[2]),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(flex: flex[0], child: panes[0]),
      _workspaceDivider(0, Axis.vertical, height),
      Expanded(flex: flex[1], child: panes[1]),
      _workspaceDivider(1, Axis.vertical, height),
      Expanded(flex: flex[2], child: panes[2]),
    ]);
  }

  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < 620;
      return Column(children: [
        const IndexTicker(),
        _terminalHeader(compact),
        Expanded(child: width >= 760
          ? _workspace(width, constraints.maxHeight - 120)
          : _mobileTerminal()),
      ]);
    }),
  );
}
