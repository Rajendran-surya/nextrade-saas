import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/trading_service.dart';

class WatchlistListPage extends ConsumerStatefulWidget {
  const WatchlistListPage({super.key});
  @override
  ConsumerState<WatchlistListPage> createState() => _WatchlistListPageState();
}

class _WatchlistListPageState extends ConsumerState<WatchlistListPage> {
  final _service = TradingService();
  List<dynamic> watchlists = [];
  bool loading = true;
  String? error;
  dynamic _unwrap(dynamic value) {
    if (value is Response) return _unwrap(value.data);
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }
  String _message(Object e) {
    if (e is DioException) {
      final body = e.response?.data;
      if (body is Map && body['error'] is Map) return body['error']['message']?.toString() ?? e.message ?? 'Request failed';
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final response = await _service.getWatchlists();
      if (mounted) setState(() { watchlists = (_unwrap(response) as List?) ?? []; loading = false; });
    } catch (e) { if (mounted) setState(() { error = _message(e); loading = false; }); }
  }

  Future<void> _createWatchlist() async {
    final controller = TextEditingController();
    final key = GlobalKey<FormState>();
    final create = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Create watchlist'),
      content: Form(key: key, child: TextFormField(controller: controller, autofocus: true, decoration: const InputDecoration(labelText: 'Watchlist name'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Create')),
      ],
    ));
    if (create == true) {
      try { await _service.createWatchlist({'name': controller.text.trim()}); await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
    }
    controller.dispose();
  }

  Future<void> _editWatchlist(Map<String, dynamic> watchlist) async {
    final controller = TextEditingController(text: watchlist['name']?.toString() ?? '');
    final key = GlobalKey<FormState>();
    final save = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Rename watchlist'),
      content: Form(key: key, child: TextFormField(controller: controller, autofocus: true, decoration: const InputDecoration(labelText: 'Watchlist name'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Save')),
      ],
    ));
    if (save == true) {
      try { await _service.updateWatchlist(watchlist['id'].toString(), {'name': controller.text.trim()}); await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
    }
    controller.dispose();
  }

  void _selectWatchlist(Map<String, dynamic> watchlist) {
    final id = watchlist['id']?.toString();
    if (id == null || id.isEmpty) return;
    Navigator.of(context).pop(id);
  }

  Future<void> _deleteWatchlist(Map<String, dynamic> watchlist) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete watchlist?'),
      content: Text('Delete "${watchlist['name']}" and its saved symbols?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (yes == true) {
      try { await _service.deleteWatchlist(watchlist['id'].toString()); await _load(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
    }
  }

  Future<void> _addSymbol(Map<String, dynamic> watchlist, {Map<String, dynamic>? editing}) async {
    final query = TextEditingController();
    List<dynamic> results = [];
    bool searching = false;
    String? searchError;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text('${editing == null ? 'Add symbol' : 'Edit symbol'} · ${watchlist['name'] ?? ''}'),
        content: SizedBox(width: 520, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: TextField(controller: query, autofocus: true, decoration: const InputDecoration(labelText: 'Search symbol or company name'), onSubmitted: (_) async {
              setDialogState(() { searching = true; searchError = null; });
              try { final r = await _service.searchInstruments(query.text.trim()); setDialogState(() { results = (_unwrap(r) as List?) ?? []; searching = false; }); }
              catch (e) { setDialogState(() { searchError = _message(e); searching = false; }); }
            })),
            IconButton(onPressed: searching ? null : () async {
              setDialogState(() { searching = true; searchError = null; });
              try { final r = await _service.searchInstruments(query.text.trim()); setDialogState(() { results = (_unwrap(r) as List?) ?? []; searching = false; }); }
              catch (e) { setDialogState(() { searchError = _message(e); searching = false; }); }
            }, icon: const Icon(Icons.search)),
          ]),
          if (searching) const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()),
          if (searchError != null) Text(searchError!, style: const TextStyle(color: Colors.red)),
          if (!searching && results.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Search the imported Angel One instrument master.')),
          SizedBox(height: 360, child: ListView.builder(
            shrinkWrap: true, itemCount: results.length, itemBuilder: (_, i) {
              final item = Map<String, dynamic>.from(results[i]);
              return ListTile(
                dense: true,
                title: Text(item['tradingSymbol']?.toString() ?? item['symbol']?.toString() ?? ''),
                subtitle: Text('${item['exchange'] ?? ''} · ${item['name'] ?? ''} · Token ${item['instrumentToken'] ?? ''}'),
                trailing: IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () async {
                  try {
                    if (editing == null) {
                      await _service.addWatchlistSymbol(watchlist['id'].toString(), {'instrumentId': item['id']});
                    } else {
                      await _service.updateWatchlistSymbol(watchlist['id'].toString(), editing['id'].toString(), {'instrumentId': item['id']});
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    await _load();
                  } catch (e) { if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_message(e)))); }
                }),
              );
            },
          )),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    ));
    query.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Watchlists'), actions: [IconButton(onPressed: loading ? null : _load, icon: const Icon(Icons.refresh))]),
      body: loading ? const Center(child: CircularProgressIndicator())
        : error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!), TextButton(onPressed: _load, child: const Text('Retry'))]))
        : watchlists.isEmpty ? const Center(child: Text('No watchlists created yet.'))
        : ListView.builder(
          itemCount: watchlists.length,
          itemBuilder: (_, i) {
            final w = Map<String, dynamic>.from(watchlists[i]);
            final syms = (w['symbols'] ?? []) as List;
            return Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: ExpansionTile(
              title: Text(w['name']?.toString() ?? ''),
              subtitle: Text('${syms.length} symbols · Select this list for TradeStation'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Use in TradeStation', icon: const Icon(Icons.check_circle_outline_rounded, size: 19), onPressed: () => _selectWatchlist(w)),
                IconButton(tooltip: 'Rename watchlist', icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => _editWatchlist(w)),
                IconButton(tooltip: 'Delete watchlist', icon: const Icon(Icons.delete_outline, size: 18), onPressed: () => _deleteWatchlist(w)),
                const Icon(Icons.expand_more),
              ]),
              children: [
                Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _addSymbol(w), icon: const Icon(Icons.add), label: const Text('Add symbol'))),
                ...syms.map((raw) {
                  final row = Map<String, dynamic>.from(raw);
                  final instrument = row['instrument'] is Map ? Map<String, dynamic>.from(row['instrument']) : <String, dynamic>{};
                  return ListTile(
                    dense: true,
                    title: Text(instrument['tradingSymbol']?.toString() ?? row['symbol']?.toString() ?? instrument['symbol']?.toString() ?? ''),
                    subtitle: Text('${instrument['exchange'] ?? row['exchange'] ?? ''} · ${instrument['name'] ?? ''}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(tooltip: 'Replace symbol', icon: const Icon(Icons.edit_outlined), onPressed: () => _addSymbol(w, editing: row)),
                      IconButton(tooltip: 'Remove symbol', icon: const Icon(Icons.delete_outline), onPressed: () async {
                        try { await _service.removeWatchlistSymbol(row['id'].toString()); await _load(); }
                        catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e)))); }
                      }),
                    ]),
                  );
                }),
              ],
            ));
          },
        ),
      floatingActionButton: FloatingActionButton.extended(onPressed: _createWatchlist, icon: const Icon(Icons.add), label: const Text('Create watchlist')),
    );
  }
}
