import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../../core/api/trading_service.dart';
import 'watchlist_list_page.dart';
import 'widgets/order_popup.dart';

class WatchlistPanel extends StatefulWidget {
  final void Function(String symbol, String exchange)? onSymbolSelected;
  final bool canTrade;
  final String? groupId;
  final List<Map<String, dynamic>> childAccounts;
  final VoidCallback? onOrderSubmitted;
  const WatchlistPanel({super.key, this.onSymbolSelected, this.canTrade = false, this.groupId, this.childAccounts = const [], this.onOrderSubmitted});

  @override
  State<WatchlistPanel> createState() => _WatchlistPanelState();
}

class _WatchlistPanelState extends State<WatchlistPanel> {
  bool _loading = true;
  String? _error;
  String? _watchlistName;
  String? _watchlistId;
  List<Map<String, dynamic>> _watchlists = [];
  List<Map<String, dynamic>> _instrumentResults = [];
  bool _searchingInstruments = false;
  Map<String, dynamic>? _editingSymbol;
  Timer? _searchTimer;
  List<Map<String, dynamic>> _symbols = [];
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _quoteTimer;
  bool _quotesLoading = false;
  bool _quotesRefreshPending = false;

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _refreshQuotes() async {
    if (_symbols.isEmpty) return;
    if (_quotesLoading) { _quotesRefreshPending = true; return; }
    _quotesLoading = true;
    try {
      final byExchange = <String, List<String>>{};
      for (final item in _symbols) {
        final exchange = item['exchange'].toString();
        (byExchange[exchange] ??= []).add(item['symbol'].toString());
      }
      final results = await Future.wait(byExchange.entries.map((entry) async {
        try {
          final response = await ApiClient.instance.get('/api/v1/market-data/quotes',
            queryParameters: {'symbols': entry.value.join(','), 'exchange': entry.key});
          final raw = _unwrap(response.data);
          final prices = <String, dynamic>{};
          if (raw is List) {
            for (final item in raw.whereType<Map>()) {
              prices[item['symbol']?.toString() ?? ''] = item['ltp'];
            }
          }
          return MapEntry(entry.key, prices);
        } catch (_) {
          return MapEntry(entry.key, <String, dynamic>{});
        }
      }));
      if (!mounted) return;
      setState(() {
        for (final result in results) {
          for (final item in _symbols) {
            if (item['exchange'] == result.key && result.value.containsKey(item['symbol'])) {
              item['ltp'] = result.value[item['symbol']];
            }
          }
        }
      });
    } finally {
      _quotesLoading = false;
      if (_quotesRefreshPending && mounted) {
        _quotesRefreshPending = false;
        _refreshQuotes();
      }
    }
  }

  Future<void> _load({String? preferredWatchlistId}) async {
    // Keep already-rendered symbols and their last prices visible during refresh.
    // Only use the full-screen loader on the very first empty load.
    setState(() { _loading = _symbols.isEmpty; _error = null; });
    try {
      final response = await ApiClient.instance.get('/api/v1/watchlists');
      final data = _unwrap(response.data);
      var lists = data is List ? data : data is Map && data['items'] is List ? data['items'] as List : <dynamic>[];
      var validLists = lists.whereType<Map>().toList();
      // A terminal watchlist is created automatically for a new user; adding a symbol never requires leaving the terminal.
      if (validLists.isEmpty) {
        await TradingService().createWatchlist({'name': 'My Watchlist', 'isDefault': true});
        final refreshed = await ApiClient.instance.get('/api/v1/watchlists');
        final refreshedData = _unwrap(refreshed.data);
        lists = refreshedData is List ? refreshedData : refreshedData is Map && refreshedData['items'] is List ? refreshedData['items'] as List : <dynamic>[];
        validLists = lists.whereType<Map>().toList();
      }
      _watchlists = validLists.map((item) => Map<String, dynamic>.from(item)).toList();
      final wantedId = preferredWatchlistId ?? _watchlistId;
      final selected = validLists.isEmpty ? null : validLists.firstWhere(
        (item) => item['id']?.toString() == wantedId,
        orElse: () => validLists.firstWhere(
          (item) => item['isDefault'] == true,
          orElse: () => validLists.first,
        ),
      );
      final symbols = <Map<String, dynamic>>[];
      if (selected != null) {
        _watchlistId = selected['id']?.toString();
        _watchlistName = selected['name']?.toString();
        final rawSymbols = selected['symbols'];
        if (rawSymbols is List) {
          for (final raw in rawSymbols) {
            if (raw is! Map) continue;
            final item = Map<String, dynamic>.from(raw);
            final instrument = item['instrument'] is Map ? Map<String, dynamic>.from(item['instrument']) : <String, dynamic>{};
            final symbol = (item['symbol'] ?? instrument['symbol'])?.toString();
            if (symbol == null || symbol.isEmpty) continue;
            final exchange = (item['exchange'] ?? instrument['exchange'] ?? 'NSE').toString();
            Map<String, dynamic>? previous;
            for (final old in _symbols) {
              if (old['symbol'] == symbol && old['exchange'] == exchange) { previous = old; break; }
            }
            symbols.add({
              'id': item['id'],
              'symbol': symbol,
              'exchange': exchange,
              'instrumentId': item['instrumentId'] ?? instrument['id'],
              if (previous?['ltp'] != null) 'ltp': previous!['ltp'],
            });
          }
        }
      } else {
        _watchlistId = null;
        _watchlistName = null;
      }
      if (mounted) setState(() { _symbols = symbols; _loading = false; });
      // Render the watchlist immediately; quotes update independently in the background.
      unawaited(_refreshQuotes());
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


  @override
  void initState() { super.initState(); _load(); _quoteTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refreshQuotes()); }

  @override
  void dispose() { _quoteTimer?.cancel(); _searchController.dispose(); super.dispose(); }

  void _searchMarketSymbols(String value) {
    _searchTimer?.cancel();
    final query = value.trim();
    setState(() { _searchQuery = query.toLowerCase(); _instrumentResults = []; });
    if (query.length < 2) return;
    _searchTimer = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      setState(() => _searchingInstruments = true);
      try {
        final response = await TradingService().searchInstruments(query);
        final raw = _unwrap(response is Response ? response.data : response);
        final list = raw is List ? raw : raw is Map && raw['items'] is List ? raw['items'] : <dynamic>[];
        if (mounted) setState(() {
          _instrumentResults = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          _searchingInstruments = false;
        });
      } catch (_) {
        if (mounted) setState(() { _instrumentResults = []; _searchingInstruments = false; });
      }
    });
  }

  Future<void> _saveInstrument(Map<String, dynamic> instrument, {Map<String, dynamic>? editing}) async {
    if (_watchlistId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create a watchlist before adding symbols')));
      return;
    }
    final instrumentId = instrument['id']?.toString();
    if (instrumentId == null || instrumentId.isEmpty) return;
    try {
      final target = editing ?? _editingSymbol;
      if (target == null) {
        await TradingService().addWatchlistSymbol(_watchlistId!, {'instrumentId': instrumentId});
      } else {
        await TradingService().updateWatchlistSymbol(_watchlistId!, target['id'].toString(), {'instrumentId': instrumentId});
      }
      if (!mounted) return;
      _searchController.clear();
      setState(() { _searchQuery = ''; _instrumentResults = []; _editingSymbol = null; });
      await _load();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(target == null ? 'Symbol added to watchlist' : 'Watchlist symbol updated')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _deleteInstrument(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null) return;
    try {
      await TradingService().removeWatchlistSymbol(id);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _openSymbolOrder(Map<String, dynamic> item, String side) async {
    if (!widget.canTrade) return;
    if (widget.groupId == null || widget.groupId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a trade community before placing a live order')));
      return;
    }
    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final screen = MediaQuery.of(dialogContext).size;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: SizedBox(
            width: screen.width >= 700 ? 650 : screen.width - 40,
            height: screen.height * .88,
            child: OrderPopup(
            symbol: item['symbol'].toString(),
            exchange: item['exchange'].toString(),
            side: side,
            groupId: widget.groupId!,
            childAccounts: widget.childAccounts,
            defaultPrice: (item['ltp'] as num?)?.toDouble(),
            ),
          ),
        );
      },
    );
    if (submitted == true && mounted) {
      widget.onOrderSubmitted?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$side order acknowledged by broker. Check Orders for the latest status.')),
      );
    }
  }

  Future<void> _manageWatchlists() async {
    final selectedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const WatchlistListPage()),
    );
    if (!mounted) return;
    await _load(preferredWatchlistId: selectedId ?? _watchlistId);
  }

  Future<void> _selectWatchlist(String? id) async {
    if (id == null || id == _watchlistId) return;
    _searchController.clear();
    setState(() {
      _watchlistId = id;
      final match = _watchlists.where((w) => w['id']?.toString() == id);
      _watchlistName = match.isEmpty ? null : match.first['name']?.toString();
      _symbols = [];
      _loading = true;
      _searchQuery = '';
      _instrumentResults = [];
      _editingSymbol = null;
    });
    await _load(preferredWatchlistId: id);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 8, 8),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('MARKET WATCH · BUY / SELL', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: .35)),
            const SizedBox(height: 3),
            if (_watchlists.isNotEmpty)
              SizedBox(
                height: 34,
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _watchlists.any((w) => w['id']?.toString() == _watchlistId) ? _watchlistId : null,
                    isExpanded: true,
                    hint: const Text('Select watchlist', style: TextStyle(fontSize: 11)),
                    icon: const Icon(Icons.expand_more_rounded, size: 18),
                    items: _watchlists.map((w) => DropdownMenuItem<String>(
                      value: w['id'].toString(),
                      child: Text(w['name']?.toString() ?? 'Watchlist', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    )).toList(),
                    onChanged: _loading || _watchlists.length < 2 ? null : _selectWatchlist,
                  ),
                ),
              )
            else
              Text(_watchlistName ?? 'No watchlists available · Create one with Manage', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ])),
          IconButton(onPressed: _loading ? null : () => _load(preferredWatchlistId: _watchlistId), tooltip: 'Refresh', icon: const Icon(Icons.refresh, size: 18)),
          IconButton(onPressed: _manageWatchlists, tooltip: 'Manage watchlists', icon: const Icon(Icons.playlist_add_rounded, size: 19)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
        child: TextField(
          controller: _searchController,
          onChanged: _searchMarketSymbols,
          decoration: InputDecoration(
            isDense: true, hintText: 'Search all instruments by symbol or company…',
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: _searchQuery.isEmpty ? null : IconButton(
              tooltip: 'Clear search', icon: const Icon(Icons.close, size: 16),
              onPressed: () { _searchController.clear(); setState(() => _searchQuery = ''); },
            ),
          ),
        ),
      ),
      if (_searchingInstruments) const LinearProgressIndicator(minHeight: 2),
      if (_searchQuery.isNotEmpty && _searchQuery.length >= 2 && !_searchingInstruments && _instrumentResults.isEmpty)
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text('No matching instruments found in the imported instrument master.', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant))),
      if (_instrumentResults.isNotEmpty) Container(
        constraints: const BoxConstraints(maxHeight: 190),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor))),
        child: ListView.separated(
          shrinkWrap: true, itemCount: _instrumentResults.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final instrument = _instrumentResults[index];
            final symbol = (instrument['tradingSymbol'] ?? instrument['symbol'] ?? '').toString();
            return ListTile(
              dense: true, title: Text(symbol, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${instrument['exchange'] ?? ''} · ${instrument['name'] ?? ''}'),
              trailing: IconButton(
                tooltip: _editingSymbol == null ? 'Add symbol' : 'Replace selected symbol', icon: Icon(_editingSymbol == null ? Icons.add_circle_outline : Icons.swap_horiz),
                onPressed: () => _saveInstrument(instrument),
              ),
            );
          },
        ),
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
                'No saved instruments yet. Search above and tap + to add directly to this terminal watchlist.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
              )))
            : RefreshIndicator(
                onRefresh: _load,
                child: Builder(builder: (context) {
                  final visible = _symbols.where((item) => _searchQuery.isEmpty || item['symbol'].toString().toLowerCase().contains(_searchQuery) || item['exchange'].toString().toLowerCase().contains(_searchQuery)).toList();
                  if (visible.isEmpty) return Center(child: Text('No matching symbols', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)));
                  return ListView.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .22),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(children: [
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                          leading: const Icon(Icons.show_chart, size: 19),
                          title: Text(item['symbol'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'monospace', fontSize: 13)),
                          subtitle: Text('${item['exchange']} · LTP ${item['ltp'] ?? '—'}', style: const TextStyle(fontSize: 12)),
                          onTap: () => widget.onSymbolSelected?.call(item['symbol'].toString(), item['exchange'].toString()),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Manage symbol',
                            onSelected: (action) {
                              if (action == 'delete') _deleteInstrument(item);
                              if (action == 'edit') {
                                _editingSymbol = item;
                                _searchController.text = item['symbol'].toString();
                                _searchMarketSymbols(item['symbol'].toString());
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choose a replacement instrument from the search results')));
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Replace symbol')),
                              PopupMenuItem(value: 'delete', child: Text('Remove symbol')),
                            ],
                          ),
                        ),
                        if (widget.canTrade) Padding(
                          padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              SizedBox(
                                width: 76,
                                height: 34,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF4EC9B0),
                                    padding: const EdgeInsets.symmetric(horizontal: 6),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () => _openSymbolOrder(item, 'BUY'),
                                  child: const Text('BUY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                                ),
                              ),
                              const SizedBox(width: 7),
                              SizedBox(
                                width: 76,
                                height: 34,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFFF14C4C),
                                    padding: const EdgeInsets.symmetric(horizontal: 6),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () => _openSymbolOrder(item, 'SELL'),
                                  child: const Text('SELL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ]),
                      ),
                    );
                  },
                );
                }),
              )),
    ]);
  }
}
