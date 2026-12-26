import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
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
import '../static-ip/external_ip_configuration_page.dart';
import '../../core/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/theme_mode_controller.dart';
import '../../core/theme/app_preferences.dart';
import 'platform_settings_page.dart';

const _bg = Color(0xFF1E1E1E);
const _panel = Color(0xFF252526);
const _blue = Color(0xFF007ACC);
const _gold = Color(0xFFD7BA7D);
const _green = Color(0xFF4EC9B0);
const _red = Color(0xFFF14C4C);

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});
  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  String _active = 'Overview';
  bool _collapsed = false;
  @override
  void initState() {
    super.initState();
    _loadBranding();
  }

  Future<void> _loadBranding() async {
    try {
      final response = await ApiClient.instance.get('/api/v1/settings');
      final raw = response.data is Map ? response.data['data'] : response.data;
      if (raw is! List) return;
      for (final row in raw.whereType<Map>()) {
        if (row['key']?.toString() != 'app.branding') continue;
        final value = row['value'];
        final config = value is Map ? value : value is String ? jsonDecode(value) : null;
        if (config is Map) {
          await AppPreferences.instance.applyBranding(
            name: (config['appName'] ?? 'NexTrade').toString(),
            whatsapp: (config['whatsappNumber'] ?? '').toString(),
            logo: config['logoBase64']?.toString(),
            clearLogo: config['logoBase64'] == null,
            favicon: config['faviconBase64']?.toString(),
            clearFavicon: config['faviconBase64'] == null,
          );
        }
        break;
      }
    } catch (_) {
      // Keep the last locally cached branding if the settings API is unavailable.
    }
  }

  final Map<String, String> _routes = {
    'Overview': '/api/v1/health',
    'Trade Communities': '/api/v1/groups',
    'Broker connections': '/api/v1/broker-accounts',
    'Server & Static IP': '/api/v1/static-ip/servers',
    'External IP Configuration': '/api/v1/static-ip/servers',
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
            if (MediaQuery.sizeOf(context).width < 1180) const SizedBox(height: 42, child: IndexTicker()),
            Expanded(child: _active == 'Overview' ? OverviewPage(onNavigate: (item) => setState(() => _active = item)) : _active == 'TradeStation' ? TerminalPage(canTrade: auth.role != UserRole.viewer) : _active == 'Orders' ? const OrdersPage() : _active == 'Trade Communities' ? const TradingGroupsPage() : (_active == 'Broker connections') ? const BrokerAccountListPage() : _active == 'Server & Static IP' ? const StaticIpPage() : _active == 'External IP Configuration' ? const ExternalIpConfigurationPage() : _active == 'Settings' ? const PlatformSettingsPage() : CrudResourcePage(title: _active, endpoint: _routes[_active]!, isSuperAdmin: auth.role == UserRole.superAdmin, isTenantAdmin: auth.role == UserRole.superAdmin || auth.role == UserRole.saasAdmin, canTrade: auth.role == UserRole.superAdmin || auth.role == UserRole.saasAdmin || auth.role == UserRole.trader, canManageWatchlists: auth.role != UserRole.viewer)),
          ])),
        ]),
        Positioned(right: 20, bottom: 20, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          _WhatsAppShortcut(),
          const SizedBox(height: 12),
          _ChatAssistantButton(onNavigate: (page) => setState(() => _active = page)),
        ])),
      ]),
    );
  }

  Future<void> _editProfile() async {
    final auth = ref.read(authProvider);
    final user = auth.user is Map ? Map<String, dynamic>.from(auth.user as Map) : <String, dynamic>{};
    final first = TextEditingController(text: user['firstName']?.toString() ?? auth.name?.split(' ').first ?? '');
    final last = TextEditingController(text: user['lastName']?.toString() ?? '');
    String? uploadedImage;
    bool removeImage = false;
    final key = GlobalKey<FormState>();
    final save = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        Widget avatar() {
          if (uploadedImage != null) {
            // uploadedImage is a complete data URI; Image.memory needs only its base64 payload.
            try {
              return Image.memory(
                base64Decode(uploadedImage!.split(',').last),
                width: 76,
                height: 76,
                fit: BoxFit.cover,
              );
            } catch (_) {
              return const Icon(Icons.broken_image_outlined, size: 34);
            }
          }
          final current = user['profileImageUrl']?.toString() ?? '';
          if (!removeImage && current.startsWith('data:image/')) {
            try { return Image.memory(base64Decode(current.split(',').last), width: 76, height: 76, fit: BoxFit.cover); } catch (_) {}
          }
          if (!removeImage && current.startsWith('https://')) {
            return Image.network(current, width: 76, height: 76, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Icon(Icons.person_rounded, size: 34));
          }
          return const Icon(Icons.person_rounded, size: 34);
        }
        return AlertDialog(
          title: const Text('Profile settings'),
          content: SizedBox(width: 440, child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              CircleAvatar(radius: 39, backgroundColor: Theme.of(ctx).colorScheme.surfaceContainerHighest, child: ClipOval(child: avatar())),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Profile photo', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Text('PNG, JPG or WebP · maximum 1 MB', style: TextStyle(fontSize: 11)),
                Wrap(spacing: 6, children: [
                  TextButton.icon(onPressed: () async {
                    final file = await FilePicker.pickFile(type: FileType.image);
                    if (file == null) return;
                    final extension = (file.extension ?? '').toLowerCase();
                    if (!['png', 'jpg', 'jpeg', 'webp'].contains(extension)) {
                      if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Use a PNG, JPG or WebP image.')));
                      return;
                    }
                    final bytes = await file.readAsBytes();
                    if (bytes.isEmpty) {
                      if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('The selected image is empty. Choose another file.')));
                      return;
                    }
                    if (bytes.length > 1024 * 1024) {
                      if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Choose a profile image under 1 MB.')));
                      return;
                    }
                    final mime = extension == 'png' ? 'png' : extension == 'webp' ? 'webp' : 'jpeg';
                    setDialogState(() { uploadedImage = 'data:image/$mime;base64,${base64Encode(bytes)}'; removeImage = false; });
                  }, icon: const Icon(Icons.upload_rounded, size: 16), label: const Text('Upload')),
                  TextButton(onPressed: () => setDialogState(() { uploadedImage = null; removeImage = true; }), child: const Text('Remove')),
                ]),
              ])),
            ]),
            const SizedBox(height: 14),
            TextFormField(controller: first, decoration: const InputDecoration(labelText: 'First name'), validator: (v) => v == null || v.trim().isEmpty ? 'First name is required' : null),
            const SizedBox(height: 10),
            TextFormField(controller: last, decoration: const InputDecoration(labelText: 'Last name')),
          ]))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Save profile')),
          ],
        );
      },
    ));
    if (save == true) {
      try {
        final response = await ApiClient.instance.patch('/api/v1/users/me/profile', data: {
          'firstName': first.text.trim(),
          'lastName': last.text.trim(),
          if (uploadedImage != null) 'profileImageUrl': uploadedImage,
          if (removeImage) 'profileImageUrl': '',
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
    first.dispose();
    last.dispose();
  }

  Widget _sidebar(String name, String email, UserRole? role) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final groups = <String, List<String>>{
      'WORKSPACE': role == UserRole.viewer ? ['Overview', 'TradeStation', 'Watchlists', 'Notifications'] : ['Overview', 'TradeStation', 'Trade Communities', 'Broker connections', if (role == UserRole.superAdmin || role == UserRole.saasAdmin) 'Server & Static IP', if (role == UserRole.superAdmin || role == UserRole.saasAdmin) 'External IP Configuration', 'Watchlists', 'Notifications'],
      'EXECUTION': role == UserRole.viewer ? ['Executions', 'Orders', 'Positions', 'P&L'] : ['Signals', 'Executions', 'Orders', 'Positions', 'P&L'],
      if (role == UserRole.superAdmin || role == UserRole.saasAdmin) 'SAAS MANAGEMENT': ['Users', 'Roles & access', 'Tenants', 'Subscriptions'],
      if (role == UserRole.superAdmin || role == UserRole.saasAdmin) 'PLATFORM': ['Settings', 'Menus & modules', 'Modules', 'Audit trail'],
    };
    return Container(color: cs.surface, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 24, 16, 24), child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: _blue.withOpacity(.14), borderRadius: BorderRadius.circular(8)), child: AppPreferences.instance.logoBytes == null ? const Icon(Icons.candlestick_chart_rounded, color: _blue) : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(AppPreferences.instance.logoBytes!, fit: BoxFit.contain)),),
        if (!_collapsed) ...[
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(AppPreferences.instance.appName.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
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
        CircleAvatar(
          radius: 17,
          backgroundColor: cs.surfaceContainerHighest,
          foregroundImage: ref.read(authProvider).user is Map && (ref.read(authProvider).user as Map)['profileImageUrl'] is String
              ? ((ref.read(authProvider).user as Map)['profileImageUrl'] as String).startsWith('data:image/')
                  ? MemoryImage(base64Decode(((ref.read(authProvider).user as Map)['profileImageUrl'] as String).split(',').last))
                  : ((ref.read(authProvider).user as Map)['profileImageUrl'] as String).startsWith('https://')
                      ? NetworkImage((ref.read(authProvider).user as Map)['profileImageUrl'] as String)
                      : null
              : null,
          child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'U', style: TextStyle(color: cs.secondary, fontWeight: FontWeight.bold)),
        ),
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
    final colorScheme = Theme.of(context).colorScheme;
    final icon = switch (label) {
      'Overview' => Icons.grid_view_rounded, 'TradeStation' => Icons.candlestick_chart_rounded, 'Trade Communities' => Icons.hub_rounded, 'Broker connections' => Icons.account_balance_rounded, 'Server & Static IP' => Icons.dns_rounded, 'External IP Configuration' => Icons.router_rounded,
      'Watchlists' => Icons.visibility_rounded, 'Signals' => Icons.bolt_rounded, 'Executions' => Icons.receipt_long_rounded,
      'Orders' => Icons.shopping_bag_outlined, 'Positions' => Icons.account_balance_wallet_outlined, 'P&L' => Icons.query_stats_rounded,
      'Users' => Icons.people_alt_rounded, 'Roles & access' => Icons.admin_panel_settings_rounded, 'Tenants' => Icons.domain_rounded,
      'Subscriptions' => Icons.credit_card_rounded, 'Notifications' => Icons.notifications_none_rounded, 'Settings' => Icons.tune_rounded,
      'Menus & modules' => Icons.widgets_rounded, 'Modules' => Icons.extension_rounded, _ => Icons.history_rounded,
    };
    return Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Tooltip(message: _collapsed ? label : '', child: InkWell(
      borderRadius: BorderRadius.circular(7), onTap: () => setState(() => _active = label),
      child: AnimatedContainer(duration: const Duration(milliseconds: 150), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11), decoration: BoxDecoration(color: selected ? _blue.withOpacity(.15) : Colors.transparent, borderRadius: BorderRadius.circular(7), border: Border.all(color: selected ? _blue.withOpacity(.25) : Colors.transparent)),
        child: Row(children: [Icon(icon, size: 18, color: selected ? _blue : colorScheme.onSurfaceVariant), if (!_collapsed) ...[const SizedBox(width: 12), Expanded(child: Text(label, style: TextStyle(color: selected ? colorScheme.onSurface : Theme.of(context).hintColor, fontSize: 12, fontWeight: selected ? FontWeight.w700 : FontWeight.w500))), if (selected) Container(width: 5, height: 5, decoration: const BoxDecoration(color: _blue, shape: BoxShape.circle))]]),
      ),
    )));
  }

  Widget _topbar(bool wide, String name, String? avatarUrl) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final showBrand = screenWidth >= 1100;
    final tickerWidth = screenWidth >= 1550 ? 500.0 : screenWidth >= 1180 ? 360.0 : 0.0;
    final logo = AppPreferences.instance.logoBytes;
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(children: [
        if (!wide)
          Builder(builder: (context) => IconButton(onPressed: () => Scaffold.of(context).openDrawer(), icon: const Icon(Icons.menu)))
        else
          IconButton(onPressed: () => setState(() => _collapsed = !_collapsed), icon: const Icon(Icons.menu_open_rounded)),
        if (showBrand) ...[
          const SizedBox(width: 4),
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(color: _blue.withValues(alpha: .12), borderRadius: BorderRadius.circular(9)),
            child: logo == null
                ? const Icon(Icons.candlestick_chart_rounded, color: _blue, size: 19)
                : ClipRRect(borderRadius: BorderRadius.circular(9), child: Image.memory(logo, fit: BoxFit.contain)),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 104),
            child: Text(AppPreferences.instance.appName, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 10),
        ],
        if (tickerWidth > 0) SizedBox(width: tickerWidth, height: 48, child: const IndexTicker()),
        const SizedBox(width: 8),
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_active, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.w800)),
          Text('ALGORITHMIC TRADING WORKSPACE', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Theme.of(context).hintColor, fontSize: 8, letterSpacing: 1.0)),
        ])),
        IconButton(
          tooltip: themeModeController.value == ThemeMode.dark ? 'Switch to light mode' : 'Switch to dark mode',
          onPressed: () => themeModeController.toggle(),
          icon: Icon(themeModeController.value == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
        ),
        IconButton(tooltip: 'Profile settings', onPressed: _editProfile, icon: const Icon(Icons.manage_accounts_outlined)),
        CircleAvatar(
          radius: 16,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundImage: avatarUrl != null && avatarUrl.startsWith('https://') ? NetworkImage(avatarUrl) : avatarUrl != null && avatarUrl.startsWith('data:image/') ? MemoryImage(base64Decode(avatarUrl.split(',').last)) : null,
          child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'U', style: const TextStyle(color: _gold, fontSize: 12)),
        ),
      ]),
    );
  }
}

class OverviewPage extends StatefulWidget { final ValueChanged<String>? onNavigate; const OverviewPage({super.key, this.onNavigate}); @override State<OverviewPage> createState() => _OverviewPageState(); }
class _OverviewPageState extends State<OverviewPage> {
  bool _loading = true; String? _error; Map<String, dynamic> _counts = {};
  Map<String, String> _errors = {};
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final paths = {'Broker connections':'/api/v1/broker-accounts','Trade Communities':'/api/v1/groups','Watchlists':'/api/v1/watchlists','Signals':'/api/v1/signals','Executions':'/api/v1/executions'};
      final errors = <String, String>{};
      final entries = await Future.wait(paths.entries.map((e) async { try { final r = await ApiClient.instance.get(e.value); return MapEntry(e.key, _listFrom(r.data).length); } on DioException catch (error) { errors[e.key] = _errorMessage(error); return MapEntry(e.key, -1); } catch (error) { errors[e.key] = error.toString(); return MapEntry(e.key, -1); } }));
      if (mounted) setState(() { _counts = Map.fromEntries(entries); _errors = errors; _loading = false; });
    } catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); }
  }
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, page) {
    final narrow = page.maxWidth < 520;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.all(narrow ? 14 : 24),
        children: [
          LayoutBuilder(builder: (context, c) {
            final heading = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Market overview', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: narrow ? 21 : 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Text('Your trading infrastructure at a glance', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
            ]);
            final refresh = OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh'), style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant, side: BorderSide(color: Theme.of(context).dividerColor)));
            if (c.maxWidth < 520) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              heading, const SizedBox(height: 10), Align(alignment: Alignment.centerLeft, child: refresh),
            ]);
            return Row(children: [Expanded(child: heading), refresh]);
          }),
          const SizedBox(height: 22),
          if (_loading) LinearProgressIndicator(minHeight: 2, color: _blue, backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest)
          else if (_error != null) _errorCard(_error!)
          else const SizedBox.shrink(),
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 1050 ? 5 : c.maxWidth > 650 ? 3 : c.maxWidth > 420 ? 2 : 1;
            final items = _counts.entries.toList();
            return GridView.builder(
              shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: items.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols, crossAxisSpacing: 12, mainAxisSpacing: 12,
                mainAxisExtent: c.maxWidth < 420 ? 112 : 118,
              ),
              itemBuilder: (_, i) {
                final e = items[i];
                return _MetricCard(title: e.key, value: e.value < 0 ? '—' : '${e.value}',
                  icon: _metricIcon(e.key), foot: e.value < 0 ? (_errors[e.key] ?? 'Request failed') : 'Live from platform API');
              },
            );
          }),
          const SizedBox(height: 18),
          LayoutBuilder(builder: (context, c) {
            if (c.maxWidth > 850) return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Expanded(flex: 3, child: _Panel(title: 'Execution pipeline', child: _Pipeline())),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: _Panel(title: 'Platform status', child: _StatusList(counts: _counts))),
            ]);
            return Column(children: [
              const _Panel(title: 'Execution pipeline', child: _Pipeline()),
              const SizedBox(height: 14),
              _Panel(title: 'Platform status', child: _StatusList(counts: _counts)),
            ]);
          }),
          const SizedBox(height: 18),
          _Panel(title: 'Quick access', child: _QuickAccess(onSelect: widget.onNavigate)),
          const SizedBox(height: 20),
          Text('Data shown here is fetched from your connected backend. Live market prices and broker execution require configured provider credentials.',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11, height: 1.4)),
        ],
      ),
    );
  });
}

class ResourcePage extends StatefulWidget { final String title; final String endpoint; const ResourcePage({super.key, required this.title, required this.endpoint}); @override State<ResourcePage> createState() => _ResourcePageState(); }
class _ResourcePageState extends State<ResourcePage> {
  bool _loading = true; String? _error; List<dynamic> _items = [];
  @override void initState() { super.initState(); _load(); }
  @override void didUpdateWidget(covariant ResourcePage oldWidget) { super.didUpdateWidget(oldWidget); if (oldWidget.endpoint != widget.endpoint) _load(); }
  Future<void> _load() async { setState(() { _loading = true; _error = null; }); try { final res = await ApiClient.instance.get(widget.endpoint); final list = _listFrom(res.data); if (mounted) setState(() { _items = list; _loading = false; }); } on DioException catch (e) { if (mounted) setState(() { _error = _errorMessage(e); _loading = false; }); } catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); } }
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, page) {
    final narrow = page.maxWidth < 520;
    return ListView(
      padding: EdgeInsets.all(narrow ? 14 : 24),
      children: [
        LayoutBuilder(builder: (context, c) {
          final heading = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: narrow ? 21 : 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text('Connected resource · ${widget.endpoint}', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11, height: 1.35)),
          ]);
          final refresh = OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Refresh'), style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant, side: BorderSide(color: Theme.of(context).dividerColor)));
          if (c.maxWidth < 520) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            heading, const SizedBox(height: 10), Align(alignment: Alignment.centerLeft, child: refresh),
          ]);
          return Row(children: [Expanded(child: heading), refresh]);
        }),
        const SizedBox(height: 20),
        if (_loading) const Center(child: Padding(padding: EdgeInsets.all(50), child: CircularProgressIndicator(color: _blue)))
        else if (_error != null) _errorCard(_error!)
        else if (_items.isEmpty) _emptyCard(widget.title)
        else ..._items.map((item) => _ResourceTile(data: item)),
      ],
    );
  });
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
              Expanded(child: Text(entry.key, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w500))),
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
      for (final item in ['TradeStation', 'Trade Communities', 'Broker connections', 'Watchlists', 'Signals', 'Executions'])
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
IconData _metricIcon(String title) => switch (title) { 'Broker connections' => Icons.account_balance_rounded, 'Trade Communities' => Icons.hub_rounded, 'Watchlists' => Icons.visibility_rounded, 'Signals' => Icons.bolt_rounded, _ => Icons.receipt_long_rounded };


class _WhatsAppShortcut extends StatelessWidget {
  @override
  Widget build(BuildContext context) => FloatingActionButton.small(
    heroTag: 'nextrade-whatsapp',
    tooltip: 'Contact support on WhatsApp',
    backgroundColor: const Color(0xFF20B96A),
    foregroundColor: Colors.white,
    onPressed: () async {
      final number = AppPreferences.instance.whatsappNumber;
      if (number.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add your WhatsApp support number in Settings → Application branding.')));
        return;
      }
      final uri = Uri.parse('https://wa.me/$number?text=Hello%20${Uri.encodeComponent(AppPreferences.instance.appName)}%20support');
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    },
    child: const CustomPaint(size: Size(23, 23), painter: _WhatsAppMarkPainter()),
  );
}

class _ChatAssistantButton extends StatelessWidget {
  final ValueChanged<String> onNavigate;
  const _ChatAssistantButton({required this.onNavigate});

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
      builder: (_) => _NexTradeAssistantSheet(onNavigate: onNavigate),
    ),
    child: const Icon(Icons.support_agent_rounded),
  );
}

class _NexTradeAssistantSheet extends StatefulWidget {
  final ValueChanged<String> onNavigate;
  const _NexTradeAssistantSheet({required this.onNavigate});
  @override
  State<_NexTradeAssistantSheet> createState() => _NexTradeAssistantSheetState();
}

class _NexTradeAssistantSheetState extends State<_NexTradeAssistantSheet> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  String? _lastTopic;
  final List<Map<String, dynamic>> _messages = [
    {'from':'assistant','text':'Hello! I’m your NexTrade guide. Tell me what you are trying to do or what is going wrong. I can walk you through the platform step by step.','action':null},
  ];

  @override
  void dispose() { _controller.dispose(); _scroll.dispose(); super.dispose(); }

  Map<String, String?> _answer(String input) {
    final q = input.toLowerCase().trim();
    if (RegExp(r'^(hi|hello|hey|good morning|good afternoon)\b').hasMatch(q)) {
      return {'text':'Hi! What would you like to work on today? You can ask me to open a screen or explain a task.','action':null};
    }
    if (q.contains('overflow') || q.contains('pixel') || q.contains('exception') || q.contains('crash') || q.contains('not working') || q.contains('blank screen')) {
      final area = q.contains('terminal') || _lastTopic == 'terminal'
          ? 'terminal'
          : q.contains('overview') || _lastTopic == null ? 'overview' : _lastTopic!;
      if (area == 'terminal') {
        _lastTopic = 'terminal';
        return {'text':'Let’s isolate the terminal issue. First check whether the community selector loads. If it says no trade communities, open Trade Communities and create or select one. If the page opens but a panel is blank, tell me which one: Watchlist, Chart or Community Activity. Please include the exact error text, but never share broker secrets.','action':'TradeStation'};
      }
      return {'text':'I can help diagnose that layout or screen error. Tell me the page name and the exact text shown (for example, “right overflowed by 12 pixels”). Also tell me whether it happens only after changing font size or layout density.','action':area == 'overview' ? 'Overview' : null};
    }
    if (q.contains('websocket') || q.contains('live price') || q.contains('market data') || q.contains('api connection')) {
      _lastTopic = 'market';
      return {'text':'Live prices use the market-data connection and your broker session. Check that the backend is running, the browser is using the correct API_BASE_URL, and the broker account is authenticated for today. If only NIFTY or BANKNIFTY is missing, share the displayed connection status and the non-sensitive backend error.','action':'TradeStation'};
    }
    if (q.contains('payment') || q.contains('purchase') || q.contains('provision')) {
      _lastTopic = 'ip';
      return {'text':'For a server or static-IP purchase, check the payment status first, then the provider provisioning status and finally the verified egress-routing status. “Provisioned” alone does not mean broker traffic is using that IP. Open Server & Static IP to inspect the current stage.','action':'Server & Static IP'};
    }
    if (q.contains('signal')) {
      _lastTopic = 'signals';
      return {'text':'Open Signals to review the signal status and its linked instrument. Before a signal can result in a live broker order, confirm the selected community, connected accounts, risk settings and trading permission. A signal by itself is not proof that an order was sent.','action':'Signals'};
    }
    if (q.contains('terminal') || q.contains('chart') || q.contains('watchlist panel')) {
      _lastTopic = 'terminal';
      return {'text':'The TradeStation has three work areas: Watchlist on the left, the selected instrument chart in the centre, and Community Activity on the right. First choose a trade community, then select a symbol. If the workspace looks blank, refresh the community list and confirm that your broker account is connected for today.','action':'TradeStation'};
    }
    if (q.contains('group')) {
      _lastTopic = 'groups';
      return {'text':'To set up a group: 1) Open Trade Communities. 2) Create a trade community with a clear name. 3) Choose the master broker account. 4) Add child broker accounts and save. Then open the TradeStation and use the community selector to switch between workspaces. A group does not log in to brokers automatically; each account must complete its broker login.','action':'Trade Communities'};
    }
    if (q.contains('broker') || q.contains('login') || q.contains('totp') || q.contains('angel')) {
      _lastTopic = 'broker';
      return {'text':'Open Broker connections, choose the broker account, and complete its daily login/OTP flow. Check that the account is ACTIVE, authenticated, and connected today. For Angel One static-IP errors, the public egress IP must exactly match the IP registered in SmartAPI. Never share your API secret or TOTP here.','action':'Broker connections'};
    }
    if (q.contains('modify') || q.contains('cancel') || q.contains('exit') || q.contains('order') || q.contains('trade')) {
      _lastTopic = 'orders';
      return {'text':'Open TradeStation → Community Activity. Use Modify or Cancel only on eligible open orders that NexTrade can match to the broker order ID. Exit sends an opposite-side market order for the live net position, so confirm the symbol and quantity carefully before proceeding. A broker acknowledgement means accepted by the broker, not necessarily filled.','action':'TradeStation'};
    }
    if (q.contains('position') || q.contains('holding') || q.contains('p&l') || q.contains('profit') || q.contains('loss')) {
      _lastTopic = 'positions';
      return {'text':'Open Positions or the Community Activity panel to review live broker positions and P&L. Values depend on the broker session and the latest quote. If no positions appear, confirm the correct community and that the broker login is valid for today.','action':'Positions'};
    }
    if (q.contains('static ip') || q.contains('server') || q.contains('ip address')) {
      _lastTopic = 'ip';
      return {'text':'Open Server & Static IP to review the provider resource and its routing state. A provisioned server is not automatically safe for broker traffic: the account-specific egress route must be configured and the outgoing public IP verified before the broker is used.','action':'Server & Static IP'};
    }
    if (q.contains('whatsapp') || q.contains('support number') || q.contains('branding') || q.contains('logo') || q.contains('font') || q.contains('layout') || q.contains('settings')) {
      _lastTopic = 'settings';
      return {'text':'Open Settings to change the application name, logo, WhatsApp support number, font family, font size and workspace density. Branding is saved to the platform settings; font and density preferences are saved for this browser.','action':'Settings'};
    }
    if (q.contains('watchlist') || q.contains('symbol') || q.contains('instrument') || q.contains('nifty') || q.contains('bank nifty')) {
      _lastTopic = 'watchlist';
      return {'text':'In the terminal Watchlist panel, search by symbol, company name or contract details. Use the plus action to add an instrument to the selected watchlist. Selecting the row loads its chart. For F&O contracts, verify the expiry, strike and lot size before placing an order.','action':'TradeStation'};
    }
    if (q.contains('how') || q.contains('it') || q.contains('this') || q.contains('that') || q.contains('still') || q.contains('same issue')) {
      if (_lastTopic == 'broker') return {'text':'For broker login, open Broker connections, select the account, and follow the displayed login steps. What exact message or error do you see after submitting the login?','action':'Broker connections'};
      if (_lastTopic == 'orders') return {'text':'For an order issue, open Community Activity and check the broker response and order ID. Are you trying to place, modify, cancel or exit a position?','action':'TradeStation'};
      if (_lastTopic == 'groups') return {'text':'For community setup, open Trade Communities and check the master account and child account assignments. Which step is failing: create, add child, or select community?','action':'Trade Communities'};
      if (_lastTopic == 'terminal') return {'text':'For a terminal issue, check that a community is selected and that at least one broker account is logged in today. Which panel is not loading: Watchlist, Chart or Community Activity?','action':'TradeStation'};
      if (_lastTopic == 'market') return {'text':'Is the market-data connection showing CONNECTING, RECONNECTING or UNAVAILABLE? Share that status and the non-sensitive error text so I can narrow it down.','action':'TradeStation'};
      if (_lastTopic == 'ip') return {'text':'Which stage is stuck: payment verification, server creation, static-IP reservation, or routing verification?','action':'Server & Static IP'};
      if (_lastTopic == 'settings') return {'text':'Which setting is not applying: app name/logo, WhatsApp number, font family, font size or layout density?','action':'Settings'};
    }
    if (q.contains('help') || q.contains('what can')) {
      return {'text':'I can guide you through Trade Communities, broker login, terminal/watchlists, orders, positions, static IP, and application settings. Describe the task or paste the non-sensitive error message and I’ll suggest the next step.','action':null};
    }
    return {'text':'I want to make sure I understand. Are you asking about a screen that will not open, a task you want to complete, or an error message? Include the screen name and the exact non-sensitive message, and I’ll guide you one step at a time.','action':null};
  }

  void _send([String? quick]) {
    final value = (quick ?? _controller.text).trim();
    if (value.isEmpty) return;
    final answer = _answer(value);
    setState(() {
      _messages.add({'from':'user','text':value});
      _messages.add({'from':'assistant','text':answer['text']!, 'action':answer['action']});
      _controller.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    });
  }

  void _openPage(String page) {
    Navigator.of(context).pop();
    widget.onNavigate(page);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .76,
    child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20,16,12,12), child: Row(children: [
        CircleAvatar(radius: 18, backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha:.12), child: Icon(Icons.support_agent_rounded, color: Theme.of(context).colorScheme.primary)),
        const SizedBox(width:10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('NexTrade assistant', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text('Guided product support · No broker secrets needed', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
        ])),
        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
      ])),
      const Divider(height:1),
      Expanded(child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        itemCount: _messages.length,
        itemBuilder: (context,index) {
          final item = _messages[index];
          final mine = item['from'] == 'user';
          return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: Container(
            constraints: const BoxConstraints(maxWidth: 480),
            margin: const EdgeInsets.only(bottom:10),
            padding: const EdgeInsets.symmetric(horizontal:14,vertical:11),
            decoration: BoxDecoration(
              color: mine ? Theme.of(context).colorScheme.primary.withValues(alpha:.13) : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item['text'] as String, style: const TextStyle(fontSize:12,height:1.5)),
              if (!mine && item['action'] is String) Padding(
                padding: const EdgeInsets.only(top:8),
                child: TextButton.icon(onPressed: () => _openPage(item['action'] as String),
                  icon: const Icon(Icons.open_in_new_rounded, size:14), label: Text('Open ${item['action']}')),
              ),
            ]),
          ));
        },
      )),
      Padding(padding: EdgeInsets.fromLTRB(14,8,14,14+MediaQuery.viewInsetsOf(context).bottom), child: Column(children: [
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          for (final q in ['Open terminal','Broker login','Order actions','App settings'])
            Padding(padding: const EdgeInsets.only(right:6), child: ActionChip(label: Text(q, style: const TextStyle(fontSize:10)), onPressed: () => _send(q))),
        ])),
        const SizedBox(height:8),
        Row(children: [
          Expanded(child: TextField(controller: _controller, onSubmitted: (_) => _send(), textInputAction: TextInputAction.send,
            decoration: const InputDecoration(hintText:'Tell me what you need help with…', prefixIcon: Icon(Icons.message_outlined)))),
          const SizedBox(width:8),
          IconButton.filled(onPressed: _send, icon: const Icon(Icons.send_rounded)),
        ]),
      ])),
    ]),
  );
}


class _WhatsAppMarkPainter extends CustomPainter {
  const _WhatsAppMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.save();
    canvas.scale(scale);
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final bubble = Path()
      ..moveTo(4.2, 19.2)
      ..lineTo(5.1, 16.4)
      ..cubicTo(3.9, 14.8, 3.3, 12.8, 3.3, 10.8)
      ..cubicTo(3.3, 5.9, 7.2, 2.4, 12, 2.4)
      ..cubicTo(16.8, 2.4, 20.7, 6.1, 20.7, 10.8)
      ..cubicTo(20.7, 15.5, 16.8, 19.2, 12, 19.2)
      ..cubicTo(10.2, 19.2, 8.7, 18.7, 7.2, 17.9)
      ..close();
    canvas.drawPath(bubble, stroke);
    final handset = Path()
      ..moveTo(8.1, 7.4)
      ..cubicTo(7.7, 7.1, 7.2, 7.3, 7, 7.8)
      ..cubicTo(6.5, 9.2, 7.6, 11.4, 9.3, 13.1)
      ..cubicTo(11, 14.8, 13.2, 15.9, 14.6, 15.4)
      ..cubicTo(15.1, 15.2, 15.4, 14.7, 15.1, 14.3)
      ..lineTo(13.8, 13.1)
      ..cubicTo(13.5, 12.8, 13.2, 12.8, 12.9, 13.1)
      ..lineTo(12.3, 13.7)
      ..cubicTo(11.2, 13.2, 10.1, 12.1, 9.6, 11)
      ..lineTo(10.2, 10.4)
      ..cubicTo(10.5, 10.1, 10.5, 9.8, 10.2, 9.5)
      ..close();
    canvas.drawPath(handset, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WhatsAppMarkPainter oldDelegate) => false;
}
