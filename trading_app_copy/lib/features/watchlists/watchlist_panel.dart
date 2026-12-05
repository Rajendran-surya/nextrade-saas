import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import 'widgets/order_popup.dart';

class WatchlistPanel extends StatefulWidget {
  final void Function(String symbol, String exchange)? onSymbolSelected;
  final bool canTrade;
  const WatchlistPanel({super.key, this.onSymbolSelected, this.canTrade = false});

  @override
  State<WatchlistPanel> createState() => _WatchlistPanelState();
}

class _WatchlistPanelState extends State<WatchlistPanel> {
  bool _loading = true;
  String? _error;
  String? _watchlistName;
  List<Map<String, dynamic>> _symbols = [];

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final response = await ApiClient.instance.get('/api/v1/watchlists');
      final data = _unwrap(response.data);
      final lists = data is List ? data : <dynamic>[];
      final validLists = lists.whereType<Map>().toList();
      final selected = validLists.isEmpty ? null : validLists.first;
      final symbols = <Map<String, dynamic>>[];
      if (selected != null) {
        _watchlistName = selected['name']?.toString();
        final rawSymbols = selected['symbols'];
        if (rawSymbols is List) {
          for (final raw in rawSymbols) {
            if (raw is! Map) continue;
            final item = Map<String, dynamic>.from(raw);
            final instrument = item['instrument'] is Map ? Map<String, dynamic>.from(item['instrument']) : <String, dynamic>{};
            final symbol = (item['symbol'] ?? instrument['symbol'])?.toString();
            if (symbol == null || symbol.isEmpty) continue;
            symbols.add({
              'id': item['id'],
              'symbol': symbol,
              'exchange': item['exchange'] ?? instrument['exchange'] ?? 'NSE',
              'instrumentId': item['instrumentId'] ?? instrument['id'],
            });
          }
        }
      } else {
        _watchlistName = null;
      }
      if (mounted) setState(() { _symbols = symbols; _loading = false; });
    } on DioException catch (error) {
      if (mounted) setState(() { _error = _message(error); _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  String _message(DioException error) {
    final body = error.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return error.message ?? 'Unable to load watchlist';
  }

  Future<void> _openOrder(Map<String, dynamic> item, String side) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => OrderPopup(
        symbol: item['symbol'].toString(),
        exchange: item['exchange'].toString(),
        side: side,
      ),
    );
  }

  @override
  void initState() { super.initState(); _load(); }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 8, 8),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Watchlist', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(_watchlistName ?? 'Your saved instruments', style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
          ])),
          IconButton(onPressed: _loading ? null : _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh, size: 18)),
        ]),
      ),
      const Divider(height: 1),
      Expanded(child: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(12), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off, color: Colors.redAccent),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ])))
          : _symbols.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(18), child: Text(
                'No saved instruments. Create a watchlist and add instruments from Watchlists in the workspace.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
              )))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView.separated(
                  itemCount: _symbols.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = _symbols[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Column(children: [
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                          leading: const Icon(Icons.show_chart, size: 19),
                          title: Text(item['symbol'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                          subtitle: Text(item['exchange'].toString()),
                          onTap: () => widget.onSymbolSelected?.call(item['symbol'].toString(), item['exchange'].toString()),
                        ),
                        if (widget.canTrade) Row(children: [
                          Expanded(child: OutlinedButton(
                            onPressed: () => _openOrder(item, 'BUY'),
                            style: OutlinedButton.styleFrom(foregroundColor: Colors.green, padding: const EdgeInsets.symmetric(vertical: 5)),
                            child: const Text('BUY', style: TextStyle(fontSize: 11)),
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: OutlinedButton(
                            onPressed: () => _openOrder(item, 'SELL'),
                            style: OutlinedButton.styleFrom(foregroundColor: Colors.red, padding: const EdgeInsets.symmetric(vertical: 5)),
                            child: const Text('SELL', style: TextStyle(fontSize: 11)),
                          )),
                        ]),
                      ]),
                    );
                  },
                ),
              )),
    ]);
  }
}
