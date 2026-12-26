import "package:flutter/material.dart";
import "package:go_router/go_router.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "../../core/providers/auth_provider.dart";

class SidebarWidget extends ConsumerWidget {
  const SidebarWidget({super.key});

  List<Map<String, dynamic>> _getSidebarItems(UserRole? role) {
    if (role == null) return [];
    final Map<String, List<Map<String, dynamic>>> items = {
      UserRole.superAdmin.displayName: [
        {"key": "dashboard", "title": "Dashboard", "icon": Icons.dashboard},
        {"key": "users", "title": "Users", "icon": Icons.people},
        {"key": "roles", "title": "Roles & Permissions", "icon": Icons.shield},
        {"key": "tenants", "title": "Tenants", "icon": Icons.business},
        {"key": "broker-configs", "title": "Broker Configurations", "icon": Icons.settings},
        {"key": "trading-groups", "title": "Trade Communities", "icon": Icons.group},
        {"key": "signals", "title": "Signals", "icon": Icons.notification_important},
        {"key": "subscriptions", "title": "Subscriptions", "icon": Icons.monetization_on},
      ],
      UserRole.saasAdmin.displayName: [
        {"key": "dashboard", "title": "Dashboard", "icon": Icons.dashboard},
        {"key": "tenants", "title": "My Tenants", "icon": Icons.business},
        {"key": "users", "title": "Users", "icon": Icons.people},
        {"key": "broker-configs", "title": "Broker Configurations", "icon": Icons.settings},
        {"key": "trading-groups", "title": "Trade Communities", "icon": Icons.group},
        {"key": "subscriptions", "title": "Subscriptions", "icon": Icons.monetization_on},
      ],
      UserRole.trader.displayName: [
        {"key": "dashboard", "title": "Dashboard", "icon": Icons.dashboard},
        {"key": "groups", "title": "Trade Communities", "icon": Icons.group},
        {"key": "accounts", "title": "Trading Accounts", "icon": Icons.account_balance_wallet},
        {"key": "watchlist", "title": "Watchlist", "icon": Icons.grid_on},
        {"key": "orders", "title": "Order Management", "icon": Icons.receipt},
        {"key": "positions", "title": "Positions", "icon": Icons.trending_up},
        {"key": "holdings", "title": "Holdings", "icon": Icons.inventory},
        {"key": "signals", "title": "Signals", "icon": Icons.notification_important},
      ],
      UserRole.viewer.displayName: [
        {"key": "dashboard", "title": "Dashboard", "icon": Icons.dashboard},
        {"key": "watchlist", "title": "Market Watch", "icon": Icons.remove},
        {"key": "positions", "title": "Positions", "icon": Icons.trending_up},
        {"key": "holdings", "title": "Holdings", "icon": Icons.inventory},
        {"key": "trade-history", "title": "Trade History", "icon": Icons.history},
      ],
    };

    return items[role.displayName] ?? [];
  }

  void _navigate(BuildContext context, String key) {
    final routes = {
      "dashboard": "/terminal",
      "users": "/users",
      "roles": "/roles",
      "tenants": "/tenants",
      "broker-configs": "/broker-accounts",
      "trading-groups": "/groups",
      "signals": "/signals",
      "subscriptions": "/subscriptions",
    };

    final route = routes[key];
    if (route != null && context.mounted) {
      context.go(route);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userRole = ref.watch(authProvider).role;
    final userName = ref.watch(authProvider).name;
    final tenantId = ref.watch(authProvider).tenantId;

    return Drawer(
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            accountName: Text(userName ?? "User"),
            accountEmail: Text(tenantId ?? "platform"),
            currentAccountPicture: const CircleAvatar(
              child: Icon(Icons.person),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                const Divider(),
                ..._getSidebarItems(userRole).map((item) => ListTile(
                  leading: Icon(item["icon"] as IconData),
                  title: Text(item["title"] as String),
                  onTap: () => _navigate(context, item["key"] as String),
                )),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text("Logout"),
                  onTap: () {
                    ref.read(authProvider.notifier).logout();
                    context.go("/login");
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
