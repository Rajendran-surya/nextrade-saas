import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/trading_service.dart';
import '../broker-accounts/broker_account_list_page.dart';
import '../groups/trading_groups_page.dart';
import '../watchlists/watchlist_panel.dart';
import 'chart_panel.dart';
import 'activity_panel.dart';

const _terminalBg = Color(0xFF1E1E1E);
const _terminalPanel = Color(0xFF252526);
const _terminalLine = Color(0xFF3C3C3C);
const _terminalMuted = Color(0xFF9DA5B4);
const _terminalBlue = Color(0xFF007ACC);
const _terminalGold = Color(0xFFD7BA7D);
const _terminalGreen = Color(0xFF4EC9B0);
const _terminalRed = Color(0xFFF14C4C);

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
  // Full-height three-column execution workspace. Group Activity receives
  // the largest share while Watchlist and Chart remain equally usable.
  String? _selectedActivityAccountId;
  int _workspaceTopFlex = 58;
  int _workspaceBottomFlex = 42;

  void _resizeWorkspace(double delta, double extent) {
    if (extent <= 0) return;
    final change = (delta / extent * 100).round();
    final nextTop = (_workspaceTopFlex + change).clamp(35, 70);
    setState(() {
      _workspaceTopFlex = nextTop;
      _workspaceBottomFlex = 100 - nextTop;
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
      final list = raw is List ? raw : raw is Map && raw['items'] is List ? raw['items'] as List : <dynamic>[];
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
        if (account is Map) result.add({...Map<String, dynamic>.from(account), 'groupRole': link['isMaster'] == true ? 'MASTER' : 'CHILD', 'groupEnabled': link['isEnabled'] == true});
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

  List<Map<String, dynamic>> get _childBrokerAccounts =>
      _groupBrokerAccounts.where((account) => account['groupRole'] != 'MASTER' && account['groupEnabled'] == true).toList();

  int get _connectedCount => _groupBrokerAccounts.where(_isConnected).length;
  String get _selectedGroupName => (_selectedGroup?['name'] ?? 'Select trading group').toString();

  Future<void> _openBrokerLogin() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrokerAccountListPage()));
    _loadGroups();
  }

  Future<void> _openGroups() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TradingGroupsPage()));
    if (mounted) _loadGroups();
  }


  Widget _brokerStatusStrip(bool compact) {
    final accounts = _groupBrokerAccounts;
    final children = accounts.where((a) => a['groupRole'] != 'MASTER').toList();
    final master = accounts.where((a) => a['groupRole'] == 'MASTER').toList();
    final connected = _connectedCount;
    final cs = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 42),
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

  Future<void> _openGroupPicker() async {
    final search = TextEditingController();
    String query = '';
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) {
        final filtered = groups.where((g) {
          final name = (g['name'] ?? '').toString().toLowerCase();
          final code = (g['groupCode'] ?? '').toString().toLowerCase();
          return name.contains(query.toLowerCase()) || code.contains(query.toLowerCase());
        }).toList();
        return AlertDialog(
          title: const Text('Choose trading group'),
          content: SizedBox(width: 420, height: 420, child: Column(children: [
            TextField(
              controller: search,
              autofocus: true,
              onChanged: (value) => refresh(() => query = value),
              decoration: InputDecoration(
                hintText: 'Search group name or code',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.isEmpty ? null : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () { search.clear(); refresh(() => query = ''); },
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(child: filtered.isEmpty
              ? const Center(child: Text('No matching groups'))
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final group = filtered[index];
                    final id = group['id'].toString();
                    final active = id == selectedGroupId;
                    return ListTile(
                      dense: true,
                      selected: active,
                      leading: Icon(Icons.hub_rounded, color: active ? Theme.of(context).colorScheme.primary : Theme.of(context).hintColor),
                      title: Text((group['name'] ?? 'Trading group').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text((group['groupCode'] ?? '').toString()),
                      trailing: active ? Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary) : null,
                      onTap: () => Navigator.of(dialogContext).pop(id),
                    );
                  },
                )),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(''), child: const Text('Clear selection')),
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Close')),
          ],
        );
      }),
    );
    search.dispose();
    if (selected == null || !mounted) return;
    setState(() { selectedGroupId = selected.isEmpty ? null : selected; _selectedActivityAccountId = null; });
  }

  Widget _terminalHeader(bool compact) {
    final accounts = _groupBrokerAccounts;
    final children = accounts.where((a) => a['groupRole'] != 'MASTER').toList();
    final master = accounts.where((a) => a['groupRole'] == 'MASTER').toList();
    final connected = _connectedCount;
    final cs = Theme.of(context).colorScheme;
    final selected = _selectedGroup;
    if (compact) {
      return Container(
        constraints: const BoxConstraints(minHeight: 54),
        margin: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: .075),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.primary.withValues(alpha: .32)),
        ),
        child: Row(children: [
          Icon(Icons.account_tree_rounded, size: 16, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(child: InkWell(
            onTap: loadingGroups ? null : groups.isEmpty ? _openGroups : _openGroupPicker,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(selected == null ? (groupError ?? (groups.isEmpty ? 'Create your first trading group' : 'Select trading group')) : (selected['name'] ?? 'Trading group').toString(),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.onSurface)),
              Text(selected == null ? (groups.isEmpty ? 'Tap to create a trading group' : 'Tap to choose workspace') : '${children.length} child accounts · $connected online',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant)),
            ]),
          )),
          if (selectedGroupId != null) IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Clear selected group',
            onPressed: () => setState(() { selectedGroupId = null; _selectedActivityAccountId = null; }),
            icon: Icon(Icons.close_rounded, size: 16, color: cs.onSurfaceVariant),
          ),
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Refresh groups', onPressed: _loadGroups,
            icon: const Icon(Icons.refresh_rounded, size: 17)),
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Broker connections', onPressed: _openBrokerLogin,
            icon: Icon(Icons.link_rounded, size: 17, color: cs.primary)),
        ]),
      );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: .055),
        border: Border.all(color: cs.primary.withValues(alpha: .28)),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(children: [
        Icon(Icons.account_tree_rounded, size: 17, color: cs.primary),
        const SizedBox(width: 9),
        Expanded(flex: compact ? 5 : 4, child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: loadingGroups || groups.isEmpty ? null : _openGroupPicker,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 5),
            child: Row(children: [
              Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(selected == null ? (groupError ?? 'Select trading group') : (selected['name'] ?? 'Trading group').toString(),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.onSurface)),
                Text(selected == null ? (groups.isEmpty ? 'Open group setup to enable trading' : 'Search and choose a workspace') : (selected['groupCode'] ?? 'ACTIVE WORKSPACE').toString(),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant)),
              ])),
              Icon(Icons.keyboard_arrow_down_rounded, color: cs.onSurfaceVariant, size: 19),
            ]),
          ),
        )),
        if (selectedGroupId != null) IconButton(
          visualDensity: VisualDensity.compact, tooltip: 'Clear selected group',
          onPressed: () => setState(() { selectedGroupId = null; _selectedActivityAccountId = null; }),
          icon: Icon(Icons.close_rounded, size: 16, color: cs.onSurfaceVariant),
        ),
        const SizedBox(width: 7),
        Container(width: 1, height: 26, color: Theme.of(context).dividerColor),
        const SizedBox(width: 10),
        Expanded(flex: compact ? 6 : 7, child: Row(children: [
          if (!compact) ...[
            Icon(Icons.workspace_premium_outlined, size: 15, color: _terminalGold),
            const SizedBox(width: 5),
            Flexible(child: Text(master.isEmpty ? 'Master: —' : 'Master: ${(master.first['accountName'] ?? master.first['clientId'] ?? 'Master').toString()}',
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
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant))),
          ] else const Spacer(),
          Icon(Icons.circle, size: 7, color: accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold),
          const SizedBox(width: 5),
          Text('$connected/${accounts.length}', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900,
            color: accounts.isNotEmpty && connected == accounts.length ? _terminalGreen : _terminalGold)),
        ])),
        const SizedBox(width: 6),
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Refresh groups',
          onPressed: _loadGroups, icon: const Icon(Icons.refresh_rounded, size: 17)),
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Broker connections',
          onPressed: _openBrokerLogin, icon: Icon(Icons.link_rounded, size: 17, color: cs.primary)),
      ]),
    );
  }

  Widget _watchlist() => WatchlistPanel(
    canTrade: widget.canTrade,
    groupId: selectedGroupId,
    childAccounts: _childBrokerAccounts,
    onOrderSubmitted: () => _activityRefresh.value++,
    onSymbolSelected: (symbol, exchange) => setState(() {
      selectedSymbol = symbol; selectedExchange = exchange;
    }),
  );

  Widget _chart() => ChartPanel(symbol: selectedSymbol, exchange: selectedExchange, canTrade: widget.canTrade, groupId: selectedGroupId, childAccounts: _childBrokerAccounts, onOrderSubmitted: () => _activityRefresh.value++);
  Widget _activity() => ActivityPanel(
    groupId: selectedGroupId,
    refreshSignal: _activityRefresh,
    selectedAccountId: _selectedActivityAccountId,
    onAccountSelected: (id) => setState(() => _selectedActivityAccountId = id),
  );

  Future<void> _openTerminalAccountPicker() async {
    final search = TextEditingController();
    String query = '';
    final accounts = _groupBrokerAccounts;
    final selected = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) {
        final filtered = accounts.where((account) {
          final q = query.trim().toLowerCase();
          if (q.isEmpty) return true;
          return ['accountName', 'clientId', 'brokerName', 'brokerCode'].any(
            (key) => (account[key] ?? '').toString().toLowerCase().contains(q));
        }).toList();
        return AlertDialog(
          title: const Text('Choose group account'),
          content: SizedBox(width: 420, height: 420, child: Column(children: [
            TextField(controller: search, autofocus: true,
              onChanged: (value) => refresh(() => query = value),
              decoration: const InputDecoration(hintText: 'Search account name, client ID or broker', prefixIcon: Icon(Icons.search_rounded))),
            const SizedBox(height: 10),
            Expanded(child: ListView.separated(
              itemCount: filtered.length + 1,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, index) {
                if (index == 0) return ListTile(
                  leading: const Icon(Icons.groups_2_outlined), title: const Text('All accounts'),
                  selected: _selectedActivityAccountId == null,
                  trailing: _selectedActivityAccountId == null ? const Icon(Icons.check_circle_rounded) : null,
                  onTap: () => Navigator.of(dialogContext).pop('__ALL__'));
                final account = filtered[index - 1];
                final id = account['id']?.toString();
                final role = (account['groupRole'] ?? 'CHILD').toString();
                final name = (account['accountName'] ?? account['clientId'] ?? 'Broker account').toString();
                final active = id != null && id == _selectedActivityAccountId;
                return ListTile(
                  leading: Icon(role == 'MASTER' ? Icons.workspace_premium_outlined : Icons.person_outline_rounded),
                  title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('$role · ${(account['brokerName'] ?? account['brokerCode'] ?? account['clientId'] ?? '').toString()}'),
                  selected: active, trailing: active ? const Icon(Icons.check_circle_rounded) : null,
                  onTap: id == null ? null : () => Navigator.of(dialogContext).pop(id));
              },
            )),
            if (filtered.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No matching accounts')),
          ])),
          actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Close'))],
        );
      }),
    );
    search.dispose();
    if (!mounted || selected == null) return;
    setState(() => _selectedActivityAccountId = selected == '__ALL__' ? null : selected);
  }

  Widget _groupCommandOverview() {
    final group = _selectedGroup;
    final accounts = _groupBrokerAccounts;
    final children = _childBrokerAccounts;
    final connected = _connectedCount;
    final cs = Theme.of(context).colorScheme;
    Map<String, dynamic>? selectedAccount;
    for (final account in accounts) {
      if (account['id']?.toString() == _selectedActivityAccountId) { selectedAccount = account; break; }
    }
    final accountLabel = selectedAccount == null
      ? 'All accounts'
      : '${selectedAccount['groupRole'] == 'MASTER' ? 'MASTER' : 'CHILD'} · ${(selectedAccount['accountName'] ?? selectedAccount['clientId'] ?? 'Account').toString()}';
    Widget metric(String label, String value, IconData icon, Color color) => Expanded(child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .7))),
      child: Row(children: [Icon(icon, size: 18, color: color), const SizedBox(width: 9), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2), Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: cs.onSurface, fontWeight: FontWeight.w900)),
      ]))],
    )));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Row(children: [
        Expanded(flex: 4, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: cs.primary.withValues(alpha: .09), borderRadius: BorderRadius.circular(11), border: Border.all(color: cs.primary.withValues(alpha: .28))),
          child: Row(children: [
            Icon(Icons.hub_rounded, color: cs.primary, size: 22), const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('ACTIVE TRADING GROUP', style: TextStyle(fontSize: 9, letterSpacing: .9, color: cs.primary, fontWeight: FontWeight.w900)),
              Text(group == null ? 'Select a group' : (group['name'] ?? 'Trading group').toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: cs.onSurface)),
              Text(group == null ? 'Choose a workspace to view accounts' : (group['groupCode'] ?? 'Group workspace').toString(), style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
            ])),
            IconButton(tooltip: 'Change trading group', onPressed: _openGroupPicker, icon: const Icon(Icons.expand_more_rounded)),
          ]),
        )),
        const SizedBox(width: 10),
        Expanded(flex: 5, child: Row(children: [
          metric('CHILD ACCOUNTS', '${children.length}', Icons.groups_2_outlined, cs.primary),
          const SizedBox(width: 8),
          metric('CONNECTED', '$connected / ${accounts.length}', Icons.wifi_rounded, connected == accounts.length && accounts.isNotEmpty ? _terminalGreen : _terminalGold),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: accounts.isEmpty ? null : _openTerminalAccountPicker,
            icon: const Icon(Icons.manage_search_rounded, size: 18),
            label: Text(accountLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 10), foregroundColor: cs.primary, side: BorderSide(color: cs.primary.withValues(alpha: .4))),
          )),
        ])),
      ]),
    );
  }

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

  Widget _workspaceDivider(double extent) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onPanUpdate: (details) => _resizeWorkspace(details.delta.dy, extent),
    child: MouseRegion(cursor: SystemMouseCursors.resizeRow, child: SizedBox(
      height: 10, child: Center(child: Container(width: 48, height: 3,
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.outlineVariant, borderRadius: BorderRadius.circular(4)))),
    )),
  );

  Widget _workspace(double width, double height) => Column(children: [
    _groupCommandOverview(),
    Expanded(flex: _workspaceTopFlex, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(flex: 36, child: Padding(padding: const EdgeInsets.fromLTRB(10, 0, 5, 0), child: _watchlist())),
      Expanded(flex: 64, child: Padding(padding: const EdgeInsets.fromLTRB(5, 0, 10, 0), child: _chart())),
    ])),
    _workspaceDivider(height),
    Expanded(flex: _workspaceBottomFlex, child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10), child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65)), borderRadius: BorderRadius.circular(12)), child: _activity()),
      ),
    )),
  ]);

  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final compact = width < 1450;
      // Keep tabs only on very narrow phones. Every viewport at 500px and
      // wider uses the three-panel terminal grid.
      final useGridWorkspace = width >= 500;
      return Column(children: [
        _terminalHeader(compact),
        Expanded(child: useGridWorkspace
          ? _workspace(width, constraints.maxHeight - 120)
          : _mobileTerminal()),
      ]);
    }),
  );
}
