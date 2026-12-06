import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api_client.dart';
import 'crud_resource_page.dart';
import '../trading-terminal/terminal_page.dart';
import '../trading-terminal/index_ticker.dart';
import '../trading-terminal/orders_page.dart';
import '../broker-accounts/broker_account_list_page.dart';
import '../groups/trading_groups_page.dart';
import '../static-ip/static_ip_page.dart';
import '../../core/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/theme_mode_controller.dart';

const _bg = Color(0xFF0B1018);
const _panel = Color(0xFF121A24);
const _panel2 = Color(0xFF182332);
const _line = Color(0xFF263548);
const _blue = Color(0xFF4C8DFF);
const _gold = Color(0xFFD8B56D);
const _muted = Color(0xFF91A0B8);
const _green = Color(0xFF27C99A);
const _red = Color(0xFFFF6B78);

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});
  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  String _active = 'Overview';
  bool _collapsed = false;
  final Map<String, String> _routes = {
    'Overview': '/api/v1/health',
    'Trading groups': '/api/v1/groups',
    'Broker connections': '/api/v1/broker-accounts',
    'Server & Static IP': '/api/v1/static-ip/servers',
    'Watchlists': '/api/v1/watchlists',
    'Signals': '/api/v1/signals',
    'Executions': '/api/v1/executions',
    'Orders': '/api/v1/executions/orders',
    'Positions': '/api/v1/executions/positions',
    'P&L': '/api/v1/executions/pnl',
    'Users': '/api/v1/users',
    'Roles & access': '/api/v1/roles',
    'Tenants': '/api/v1/tenants',
    'Subscriptions': '/api/v1/subscriptions/plans',
    'Notifications': '/api/v1/notifications/preferences',
    'Settings': '/api/v1/settings',
    'Menus & modules': '/api/v1/menus',
    'Modules': '/api/v1/modules',
    'Audit trail': '/api/v1/audit-logs',
  };

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: wide ? null : Drawer(backgroundColor: Theme.of(context).colorScheme.surface, child: _sidebar(auth.name ?? 'Trader', auth.email ?? '', auth.role)),
      body: Stack(children: [
        Row(children: [
          if (wide) AnimatedContainer(duration: const Duration(milliseconds: 180), width: _collapsed ? 78 : 252, child: _sidebar(auth.name ?? 'Trader', auth.email ?? '', auth.role)),
          Expanded(child: Column(children: [
            _topbar(wide, auth.name ?? 'Trader', auth.user is Map ? auth.user['profileImageUrl']?.toString() : null),
            const SizedBox(height: 42, child: IndexTicker()),
            Expanded(child: _active == 'Overview' ? OverviewPage(onNavigate: (item) => setState(() => _active = item)) : _active == 'Trading terminal' ? TerminalPage(canTrade: auth.role != UserRole.viewer) : _active == 'Orders' ? const OrdersPage() : _active == 'Trading groups' ? const TradingGroupsPage() : (_active == 'Broker connections') ? const BrokerAccountListPage() : _active == 'Server & Static IP' ? const StaticIpPage() : CrudResourcePage(title: _active, endpoint: _routes[_active]!, isSuperAdmin: auth.role == UserRole.superAdmin, isTenantAdmin: auth.role == UserRole.superAdmin || auth.role == UserRole.saasAdmin, canTrade: auth.role == UserRole.superAdmin || auth.role == UserRole.saasAdmin || auth.role == UserRole.trader, canManageWatchlists: auth.role != UserRole.viewer)),
          ])),
        ]),
        Positioned(right: 20, bottom: 88, child: _WhatsAppShortcut()),
        Positioned(right: 20, bottom: 20, child: _ChatAssistantButton()),
      ]),
    );
  }

  Future<void> _editProfile() async {
    final auth = ref.read(authProvider);
    final user = auth.user is Map ? Map<String, dynamic>.from(auth.user as Map) : <String, dynamic>{};
    final first = TextEditingController(text: user['firstName']?.toString() ?? auth.name?.split(' ').first ?? '');
    final last = TextEditingController(text: user['lastName']?.toString() ?? '');
    final image = TextEditingController(text: user['profileImageUrl']?.toString() ?? '');
    final key = GlobalKey<FormState>();
    final save = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Profile settings'),
      content: SizedBox(width: 420, child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: first, decoration: const InputDecoration(labelText: 'First name'), validator: (v) => v == null || v.trim().isEmpty ? 'First name is required' : null),
        const SizedBox(height: 10),
        TextFormField(controller: last, decoration: const InputDecoration(labelText: 'Last name')),
        const SizedBox(height: 10),
        TextFormField(controller: image, decoration: const InputDecoration(labelText: 'Profile image HTTPS URL', helperText: 'Paste a publicly accessible image URL'), keyboardType: TextInputType.url,
          validator: (v) => v != null && v.trim().isNotEmpty && !v.trim().startsWith('https://') ? 'Use a secure HTTPS image URL' : null),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Save profile')),
      ],
    ));
    if (save == true) {
      try {
        final response = await ApiClient.instance.patch('/api/v1/users/me/profile', data: {
          'firstName': first.text.trim(), 'lastName': last.text.trim(), 'profileImageUrl': image.text.trim(),
        });
        final raw = response.data is Map ? response.data['data'] : null;
        if (raw is Map) ref.read(authProvider.notifier).applyProfile(Map<String, dynamic>.from(raw));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated')));
      } on DioException catch (e) {
        final body = e.response?.data;
        final message = body is Map ? body['message']?.toString() ?? e.message ?? 'Profile update failed' : e.message ?? 'Profile update failed';
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
    first.dispose(); last.dispose(); image.dispose();
  }

  Widget _sidebar(String name, String email, UserRole? role) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final groups = <String, List<String>>{
      'WORKSPACE': role == UserRole.viewer ? ['Overview', 'Trading terminal', 'Watchlists', 'Notifications'] : ['Overview', 'Trading terminal', 'Trading groups', 'Broker connections', if (role == UserRole.superAdmin || role == UserRole.saasAdmin) 'Server & Static IP', 'Watchlists', 'Notifications'],
      'EXECUTION': role == UserRole.viewer ? ['Executions', 'Orders', 'Positions', 'P&L'] : ['Signals', 'Executions', 'Orders', 'Positions', 'P&L'],
      if (role == UserRole.superAdmin || role == UserRole.saasAdmin) 'SAAS MANAGEMENT': ['Users', 'Roles & access', 'Tenants', 'Subscriptions'],
      if (role == UserRole.superAdmin || role == UserRole.saasAdmin) 'PLATFORM': ['Settings', 'Menus & modules', 'Modules', 'Audit trail'],
    };
    return Container(color: cs.surface, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 24, 16, 24), child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: _blue.withOpacity(.14), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.candlestick_chart_rounded, color: _blue)),
        if (!_collapsed) ...[
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('NEXTRADE', style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            Text('ALGO PLATFORM', style: TextStyle(color: theme.hintColor, fontSize: 9, letterSpacing: 1.7)),
          ])),
        ],
      ])),
      Divider(color: theme.dividerColor, height: 1),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(12, 18, 12, 12), children: [
        for (final entry in groups.entries) ...[
          if (!_collapsed) Padding(padding: const EdgeInsets.fromLTRB(12, 16, 8, 8), child: Text(entry.key, style: TextStyle(color: theme.hintColor, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.5))),
          for (final item in entry.value) _navItem(item),
        ],
      ])),
      Divider(color: theme.dividerColor, height: 1),
      Padding(padding: const EdgeInsets.all(12), child: Row(children: [
        CircleAvatar(radius: 17, backgroundColor: cs.surfaceContainerHighest, child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'U', style: TextStyle(color: cs.secondary, fontWeight: FontWeight.bold))),
        if (!_collapsed) ...[
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cs.onSurface, fontSize: 12, fontWeight: FontWeight.w700)),
            Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.hintColor, fontSize: 10)),
          ])),
          IconButton(tooltip: 'Sign out', onPressed: () async { await ref.read(authProvider.notifier).logout(); if (mounted) context.go('/login'); }, icon: Icon(Icons.logout_rounded, color: theme.hintColor, size: 18)),
        ],
      ])),
    ]));
  }

  Widget _navItem(String label) {
    final selected = _active == label;
    final icon = switch (label) {
      'Overview' => Icons.grid_view_rounded, 'Trading terminal' => Icons.candlestick_chart_rounded, 'Trading groups' => Icons.hub_rounded, 'Broker connections' => Icons.account_balance_rounded, 'Server & Static IP' => Icons.dns_rounded,
      'Watchlists' => Icons.visibility_rounded, 'Signals' => Icons.bolt_rounded, 'Executions' => Icons.receipt_long_rounded,
      'Orders' => Icons.shopping_bag_outlined, 'Positions' => Icons.account_balance_wallet_outlined, 'P&L' => Icons.query_stats_rounded,
      'Users' => Icons.people_alt_rounded, 'Roles & access' => Icons.admin_panel_settings_rounded, 'Tenants' => Icons.domain_rounded,
      'Subscriptions' => Icons.credit_card_rounded, 'Notifications' => Icons.notifications_none_rounded, 'Settings' => Icons.tune_rounded,
      'Menus & modules' => Icons.widgets_rounded, 'Modules' => Icons.extension_rounded, _ => Icons.history_rounded,
    };
    return Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Tooltip(message: _collapsed ? label : '', child: InkWell(
      borderRadius: BorderRadius.circular(7), onTap: () => setState(() => _active = label),
      child: AnimatedContainer(duration: const Duration(milliseconds: 150), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11), decoration: BoxDecoration(color: selected ? _blue.withOpacity(.15) : Colors.transparent, borderRadius: BorderRadius.circular(7), border: Border.all(color: selected ? _blue.withOpacity(.25) : Colors.transparent)),
        child: Row(children: [Icon(icon, size: 18, color: selected ? _blue : _muted), if (!_collapsed) ...[const SizedBox(width: 12), Expanded(child: Text(label, style: TextStyle(color: selected ? Theme.of(context).colorScheme.onSurface : Theme.of(context).hintColor, fontSize: 12, fontWeight: selected ? FontWeight.w700 : FontWeight.w500))), if (selected) Container(width: 5, height: 5, decoration: const BoxDecoration(color: _blue, shape: BoxShape.circle))]]),
      ),
    )));
  }

  Widget _topbar(bool wide, String name, String? avatarUrl) => Container(
    height: 72,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    decoration: BoxDecoration(
      color: Theme.of(context).scaffoldBackgroundColor,
      border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
    ),
    child: Row(children: [
      if (!wide)
        Builder(builder: (context) => IconButton(onPressed: () => Scaffold.of(context).openDrawer(), icon: const Icon(Icons.menu)))
      else
        IconButton(onPressed: () => setState(() => _collapsed = !_collapsed), icon: const Icon(Icons.menu_open_rounded)),
      const SizedBox(width: 8),
      Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_active, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 17, fontWeight: FontWeight.w800)),
        Text('ALGORITHMIC TRADING WORKSPACE', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 9, letterSpacing: 1.3)),
      ])),
      IconButton(
        tooltip: themeModeController.value == ThemeMode.dark ? 'Switch to light mode' : 'Switch to dark mode',
        onPressed: () => themeModeController.toggle(),
        icon: Icon(themeModeController.value == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
      ),
      IconButton(tooltip: 'Profile settings', onPressed: _editProfile, icon: const Icon(Icons.manage_accounts_outlined)),
      CircleAvatar(
        radius: 17,
        backgroundColor: _panel2,
        foregroundImage: avatarUrl != null && avatarUrl.startsWith('https://') ? NetworkImage(avatarUrl) : null,
        child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'U', style: const TextStyle(color: _gold, fontSize: 12)),
      ),
    ]),
  );
}

class OverviewPage extends StatefulWidget { final ValueChanged<String>? onNavigate; const OverviewPage({super.key, this.onNavigate}); @override State<OverviewPage> createState() => _OverviewPageState(); }
class _OverviewPageState extends State<OverviewPage> {
  bool _loading = true; String? _error; Map<String, dynamic> _counts = {};
  Map<String, String> _errors = {};
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final paths = {'Broker connections':'/api/v1/broker-accounts','Trading groups':'/api/v1/groups','Watchlists':'/api/v1/watchlists','Signals':'/api/v1/signals','Executions':'/api/v1/executions'};
      final errors = <String, String>{};
      final entries = await Future.wait(paths.entries.map((e) async { try { final r = await ApiClient.instance.get(e.value); return MapEntry(e.key, _listFrom(r.data).length); } on DioException catch (error) { errors[e.key] = _errorMessage(error); return MapEntry(e.key, -1); } catch (error) { errors[e.key] = error.toString(); return MapEntry(e.key, -1); } }));
      if (mounted) setState(() { _counts = Map.fromEntries(entries); _errors = errors; _loading = false; });
    } catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); }
  }
  @override Widget build(BuildContext context) => RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(24), children: [
    Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Market overview', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 24, fontWeight: FontWeight.w900)), const SizedBox(height: 5), Text('Your trading infrastructure at a glance', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12))])), OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh'), style: OutlinedButton.styleFrom(foregroundColor: _muted, side: const BorderSide(color: _line))) ]),
    const SizedBox(height: 22),
    if (_loading) const LinearProgressIndicator(minHeight: 2, color: _blue, backgroundColor: _line) else if (_error != null) _errorCard(_error!) else const SizedBox.shrink(),
    LayoutBuilder(builder: (context, c) { final cols = c.maxWidth > 1050 ? 5 : c.maxWidth > 650 ? 3 : 2; final items = _counts.entries.toList(); return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: items.length, gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 118), itemBuilder: (_, i) { final e = items[i]; return _MetricCard(title: e.key, value: e.value < 0 ? '—' : '${e.value}', icon: _metricIcon(e.key), foot: e.value < 0 ? (_errors[e.key] ?? 'Request failed') : 'Live from platform API'); }); }),
    const SizedBox(height: 18),
    LayoutBuilder(builder: (context, c) => c.maxWidth > 850 ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Expanded(flex: 3, child: _Panel(title: 'Execution pipeline', child: _Pipeline())), const SizedBox(width: 14), Expanded(flex: 2, child: _Panel(title: 'Platform status', child: _StatusList(counts: _counts)))]) : const Column(children: [ _Panel(title: 'Execution pipeline', child: _Pipeline()) ])),
    const SizedBox(height: 18), _Panel(title: 'Quick access', child: _QuickAccess(onSelect: widget.onNavigate)),
    const SizedBox(height: 20), const Text('Data shown here is fetched from your connected backend. Live market prices and broker execution require configured provider credentials.', style: TextStyle(color: _muted, fontSize: 10)),
  ]));
}

class ResourcePage extends StatefulWidget { final String title; final String endpoint; const ResourcePage({super.key, required this.title, required this.endpoint}); @override State<ResourcePage> createState() => _ResourcePageState(); }
class _ResourcePageState extends State<ResourcePage> {
  bool _loading = true; String? _error; List<dynamic> _items = [];
  @override void initState() { super.initState(); _load(); }
  @override void didUpdateWidget(covariant ResourcePage oldWidget) { super.didUpdateWidget(oldWidget); if (oldWidget.endpoint != widget.endpoint) _load(); }
  Future<void> _load() async { setState(() { _loading = true; _error = null; }); try { final res = await ApiClient.instance.get(widget.endpoint); final list = _listFrom(res.data); if (mounted) setState(() { _items = list; _loading = false; }); } on DioException catch (e) { if (mounted) setState(() { _error = _errorMessage(e); _loading = false; }); } catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); } }
  @override Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(24), children: [Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)), const SizedBox(height: 5), Text('Connected resource · ${widget.endpoint}', style: const TextStyle(color: _muted, fontSize: 11))])), OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh'), style: OutlinedButton.styleFrom(foregroundColor: _muted, side: const BorderSide(color: _line))) ]), const SizedBox(height: 20), if (_loading) const Center(child: Padding(padding: EdgeInsets.all(50), child: CircularProgressIndicator(color: _blue))) else if (_error != null) _errorCard(_error!) else if (_items.isEmpty) _emptyCard(widget.title) else ..._items.map((item) => _ResourceTile(data: item)),]);
}

class _MetricCard extends StatelessWidget {
  final String title, value, foot; final IconData icon;
  const _MetricCard({required this.title, required this.value, required this.icon, required this.foot});
  @override Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(icon, color: cs.primary, size: 17), const Spacer(), Icon(Icons.north_east, color: Theme.of(context).hintColor, size: 13)]),
        const Spacer(), Text(value, style: TextStyle(color: cs.onSurface, fontSize: 25, fontWeight: FontWeight.w900)),
        Text(title, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4), Text(foot, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 8)),
      ]));
  }
}
class _Panel extends StatelessWidget {
  final String title; final Widget child;
  const _Panel({required this.title, required this.child});
  @override Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(width: double.infinity, padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: cs.onSurface, fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16), child,
      ]));
  }
}
class _Pipeline extends StatelessWidget {
  const _Pipeline();
  @override Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final steps = ['Master account', 'Signal validation', 'Risk checks', 'Child accounts', 'Broker acknowledgement'];
    return Wrap(spacing: 8, runSpacing: 10, children: [for (var i=0;i<steps.length;i++)
      Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(9), border: Border.all(color: Theme.of(context).dividerColor)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('${i+1}'.padLeft(2,'0'), style: TextStyle(color: cs.secondary, fontSize: 10, fontWeight: FontWeight.w900)),
          const SizedBox(width: 7), Text(steps[i], style: TextStyle(color: cs.onSurface, fontSize: 10)),
        ]))
    ]);
  }
}
class _StatusList extends StatelessWidget {
  final Map<String, dynamic> counts;
  const _StatusList({required this.counts});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: counts.entries.map((entry) {
        final failed = entry.value < 0;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(child: Text(entry.key, style: const TextStyle(color: _muted, fontSize: 11))),
              Icon(failed ? Icons.warning_amber_rounded : Icons.check_circle, color: failed ? _gold : _green, size: 14),
              const SizedBox(width: 6),
              Text(failed ? 'Check API' : 'Connected', style: TextStyle(color: failed ? _gold : _green, fontSize: 10)),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _QuickAccess extends StatelessWidget {
  final ValueChanged<String>? onSelect;
  const _QuickAccess({this.onSelect});
  @override Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final item in ['Trading terminal', 'Trading groups', 'Broker accounts', 'Watchlists', 'Signals', 'Executions'])
        ActionChip(
          avatar: Icon(Icons.arrow_outward, size: 14, color: cs.primary),
          label: Text(item, style: TextStyle(color: cs.onSurface, fontSize: 11)),
          backgroundColor: cs.surfaceContainerHighest,
          side: BorderSide(color: Theme.of(context).dividerColor),
          onPressed: () => onSelect?.call(item),
        ),
    ]);
  }
}
class _ResourceTile extends StatelessWidget {
  final dynamic data; const _ResourceTile({required this.data});
  @override Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final map = data is Map ? Map<String,dynamic>.from(data) : {'value': data};
    final title = (map['name'] ?? map['symbol'] ?? map['email'] ?? map['code'] ?? map['id'] ?? 'Record').toString();
    final subtitle = map.entries.where((e) => e.key != 'id' && e.value != null && e.value is! Map && e.value is! List).take(3).map((e) => '${e.key}: ${e.value}').join('   ·   ');
    return Container(margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(11), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Row(children: [
        Container(width: 34, height: 34, decoration: BoxDecoration(color: cs.primary.withOpacity(.12), borderRadius: BorderRadius.circular(9)), child: Icon(Icons.data_object, color: cs.primary, size: 17)),
        const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: cs.onSurface, fontSize: 12, fontWeight: FontWeight.w700)),
          if (subtitle.isNotEmpty) Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
        ])), Icon(Icons.chevron_right, color: Theme.of(context).hintColor),
      ]));
  }
}
Widget _errorCard(String message) => Builder(builder: (context) { final cs = Theme.of(context).colorScheme; return Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: cs.error.withOpacity(.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: cs.error.withOpacity(.3))), child: Row(children: [Icon(Icons.error_outline, color: cs.error), const SizedBox(width: 10), Expanded(child: Text(message, style: TextStyle(color: cs.onSurface, fontSize: 11)))])); });
Widget _emptyCard(String title) => Builder(builder: (context) { final cs = Theme.of(context).colorScheme; return Container(padding: const EdgeInsets.all(32), decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)), child: Column(children: [Icon(Icons.inbox_outlined, color: Theme.of(context).hintColor, size: 30), const SizedBox(height: 10), Text('No $title found', style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w700)), const SizedBox(height: 5), Text('This view is connected to the backend. Create records through the configured API to see them here.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10))])); });
List<dynamic> _listFrom(dynamic response) { dynamic value = response; if (value is Map && value.containsKey('data')) value = value['data']; if (value is Map && value['items'] is List) value = value['items']; if (value is List) return value; if (value is Map) return [value]; return []; }
String _errorMessage(DioException error) { final body = error.response?.data; if (body is Map) { final nested = body['error']; if (nested is Map && nested['message'] != null) return nested['message'].toString(); if (body['message'] != null) return body['message'].toString(); } return error.message ?? 'Request failed'; }
IconData _metricIcon(String title) => switch (title) { 'Broker accounts' => Icons.account_balance_rounded, 'Trading groups' => Icons.hub_rounded, 'Watchlists' => Icons.visibility_rounded, 'Signals' => Icons.bolt_rounded, _ => Icons.receipt_long_rounded };


class _WhatsAppShortcut extends StatelessWidget {
  @override
  Widget build(BuildContext context) => FloatingActionButton.small(
    heroTag: 'nextrade-whatsapp',
    tooltip: 'Contact on WhatsApp',
    backgroundColor: const Color(0xFF20B96A),
    foregroundColor: Colors.white,
    onPressed: () async {
      final uri = Uri.parse('https://wa.me/?text=Hello%20NexTrade%20support');
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    },
    child: const Text('WA', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
  );
}

class _ChatAssistantButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) => FloatingActionButton(
    heroTag: 'nextrade-chat-assistant',
    tooltip: 'NexTrade assistant',
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _NexTradeAssistantSheet(),
    ),
    child: const Icon(Icons.auto_awesome_rounded),
  );
}

class _NexTradeAssistantSheet extends StatefulWidget {
  const _NexTradeAssistantSheet();
  @override
  State<_NexTradeAssistantSheet> createState() => _NexTradeAssistantSheetState();
}

class _NexTradeAssistantSheetState extends State<_NexTradeAssistantSheet> {
  final _controller = TextEditingController();
  final List<Map<String, String>> _messages = [
    {'from':'assistant','text':'Hi! I can guide you around NexTrade. Ask about groups, broker connections, orders, static IP setup or the terminal.'},
  ];

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  String _answer(String input) {
    final q = input.toLowerCase();
    if (q.contains('group')) return 'Open Trading groups to create a workspace, choose a master broker account and add child accounts. In the terminal, use the searchable group selector to switch workspaces.';
    if (q.contains('broker') || q.contains('login')) return 'Open Broker connections, select the broker account and complete its login flow. The terminal shows the current group connection status.';
    if (q.contains('order') || q.contains('modify') || q.contains('cancel') || q.contains('exit')) return 'Open Trading terminal → Group Activity. Use Orders to review submitted orders and Positions to review open positions. Modify and cancel are available only for eligible NexTrade-submitted broker orders.';
    if (q.contains('ip') || q.contains('server')) return 'Open Server & Static IP to view available plans and the provisioning status of purchased infrastructure. A server is not ready for broker traffic until its egress route is verified.';
    if (q.contains('watchlist') || q.contains('symbol')) return 'Use the Watchlist panel in Trading terminal. Search for an instrument and add it to the selected watchlist; selecting a symbol loads its chart.';
    return 'I can help with Trading groups, Broker connections, Orders, Positions, Watchlists and Server & Static IP. For account-specific issues, contact your platform administrator.';
  }

  void _send([String? quick]) {
    final value = (quick ?? _controller.text).trim();
    if (value.isEmpty) return;
    setState(() {
      _messages.add({'from':'user','text':value});
      _messages.add({'from':'assistant','text':_answer(value)});
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .72,
    child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20,16,12,12), child: Row(children: [
        Icon(Icons.auto_awesome_rounded, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width:10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('NexTrade assistant', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text('Product help and navigation', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
        ])),
        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
      ])),
      const Divider(height:1),
      Expanded(child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _messages.length,
        itemBuilder: (context,index) {
          final item = _messages[index];
          final mine = item['from'] == 'user';
          return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            margin: const EdgeInsets.only(bottom:10),
            padding: const EdgeInsets.symmetric(horizontal:14,vertical:11),
            decoration: BoxDecoration(
              color: mine ? Theme.of(context).colorScheme.primary.withValues(alpha:.13) : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Text(item['text']!, style: const TextStyle(fontSize:12,height:1.45)),
          ));
        },
      )),
      Padding(padding: EdgeInsets.fromLTRB(14,8,14,14+MediaQuery.viewInsetsOf(context).bottom), child: Row(children: [
        Expanded(child: TextField(controller: _controller, onSubmitted: (_) => _send(), textInputAction: TextInputAction.send,
          decoration: const InputDecoration(hintText:'Ask NexTrade…', prefixIcon: Icon(Icons.message_outlined)))),
        const SizedBox(width:8),
        IconButton.filled(onPressed: _send, icon: const Icon(Icons.send_rounded)),
      ])),
    ]),
  );
}
