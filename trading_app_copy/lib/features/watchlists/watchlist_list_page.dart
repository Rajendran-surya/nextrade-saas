import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/trading_service.dart';

class WatchlistListPage extends ConsumerStatefulWidget {
  const WatchlistListPage({super.key});
  @override
  ConsumerState<WatchlistListPage> createState() => _WatchlistListPageState();
}

class _WatchlistListPageState extends ConsumerState<WatchlistListPage> {
  List<dynamic> watchlists = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await TradingService().getWatchlists();
    setState(() {
      watchlists = (res['data'] ?? []) as List;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Watchlists')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: watchlists.length,
              itemBuilder: (_, i) {
                final w = watchlists[i];
                final syms = (w['symbols'] ?? []) as List;
                return ListTile(
                  title: Text(w['name'] ?? ''),
                  subtitle: Text('${syms.length} symbols  •  ${w['code']}'),
                  trailing: const Icon(Icons.chevron_right),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () {},
      ),
    );
  }
}