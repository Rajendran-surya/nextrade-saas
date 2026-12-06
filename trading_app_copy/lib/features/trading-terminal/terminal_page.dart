import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/trading_service.dart';
import '../broker-accounts/broker_account_list_page.dart';
import '../watchlists/watchlist_panel.dart';
import 'chart_panel.dart';
import 'activity_panel.dart';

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
    final connected = _connectedCount;
    return Container(
      margin: EdgeInsets.fromLTRB(compact ? 12 : 20, 0, compact ? 12 : 20, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Theme.of(context).colorScheme.surfaceContainerHighest, Theme.of(context).colorScheme.surface]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _terminalBlue.withValues(alpha: .25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.account_balance_rounded, color: _terminalGold, size: 17),
          const SizedBox(width: 8),
          Expanded(child: Text('GROUP BROKER CONNECTIONS', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 10, letterSpacing: 1.1, fontWeight: FontWeight.w900))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: (accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold).withValues(alpha: .13), borderRadius: BorderRadius.circular(20)),
            child: Text('$connected / ${accounts.length} ONLINE', style: TextStyle(color: accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold, fontSize: 9, fontWeight: FontWeight.w900))),
          const SizedBox(width: 8),
          TextButton.icon(onPressed: _openBrokerLogin, icon: const Icon(Icons.login_rounded, size: 14), label: const Text('Broker login'),
            style: TextButton.styleFrom(foregroundColor: _terminalBlue, textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800), padding: const EdgeInsets.symmetric(horizontal: 8))),
        ]),
        const SizedBox(height: 11),
        if (accounts.isEmpty)
          const Text('No broker accounts are linked to this group. Add accounts and connect Angel One to enable live terminal data.',
            style: TextStyle(color: _terminalMuted, fontSize: 11, height: 1.4))
        else
          Wrap(spacing: 8, runSpacing: 8, children: accounts.map((account) {
            final online = _isConnected(account);
            final role = account['groupRole'] == 'MASTER' ? 'MASTER' : 'CHILD';
            final name = (account['accountName'] ?? account['clientId'] ?? 'Broker account').toString();
            return Container(
              constraints: const BoxConstraints(maxWidth: 260),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10), border: Border.all(color: (online ? _terminalGreen : _terminalRed).withValues(alpha: .25))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 7, color: online ? _terminalGreen : _terminalRed),
                const SizedBox(width: 7),
                Flexible(child: Text(name, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 10, fontWeight: FontWeight.w700))),
                const SizedBox(width: 7),
                Text(role, style: const TextStyle(color: _terminalGold, fontSize: 8, fontWeight: FontWeight.w900)),
                const SizedBox(width: 6),
                Text(online ? 'CONNECTED' : 'LOGIN REQUIRED', style: TextStyle(color: online ? _terminalGreen : _terminalRed, fontSize: 8, fontWeight: FontWeight.w900)),
              ]),
            );
          }).toList()),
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

  Widget _watchlist() => WatchlistPanel(canTrade: false, onSymbolSelected: (symbol, exchange) => setState(() {
    selectedSymbol = symbol; selectedExchange = exchange;
  }));

  Widget _chart() => ChartPanel(symbol: selectedSymbol, exchange: selectedExchange, canTrade: widget.canTrade, groupId: selectedGroupId);
  Widget _activity() => ActivityPanel(groupId: selectedGroupId);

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

  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < 620;
      final desktop = width >= 1360;
      final tablet = width >= 760 && width < 1360;
      return Column(children: [
        _groupSelector(compact),
        _terminalTitle(compact),
        _brokerStatusStrip(compact),
        const Divider(height: 1, color: _terminalLine),
        Expanded(child: desktop
          ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: 4, child: _watchlist()),
              const VerticalDivider(width: 1, color: _terminalLine),
              Expanded(flex: 2, child: _chart()),
              const VerticalDivider(width: 1, color: _terminalLine),
              Expanded(flex: 4, child: _activity()),
            ])
          : tablet
            ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(width: (width * .30).clamp(245.0, 320.0), child: _watchlist()),
                const VerticalDivider(width: 1, color: _terminalLine),
                Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 2, child: _chart()), const VerticalDivider(width: 1, color: _terminalLine), Expanded(flex: 4, child: _activity()),
                ])),
              ])
            : _mobileTerminal()),
      ]);
    }),
  );
}
