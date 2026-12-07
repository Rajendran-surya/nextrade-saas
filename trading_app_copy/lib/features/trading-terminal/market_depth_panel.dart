import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';

class MarketDepthPanel extends StatefulWidget {
  final String symbol;
  final String exchange;
  const MarketDepthPanel({super.key, required this.symbol, required this.exchange});

  @override
  State<MarketDepthPanel> createState() => _MarketDepthPanelState();
}

class _MarketDepthPanelState extends State<MarketDepthPanel> {
  Timer? _timer;
  bool _loading = true;
  bool _inFlight = false;
  String? _error;
  Map<String, dynamic> _depth = {};

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void didUpdateWidget(covariant MarketDepthPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol != widget.symbol || oldWidget.exchange != widget.exchange) {
      _depth = {};
      _loading = true;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _load({bool silent = false}) async {
    if (_inFlight) return;
    _inFlight = true;
    if (!silent && mounted) setState(() { _loading = true; _error = null; });
    try {
      final response = await ApiClient.instance.get('/api/v1/market-data/depth',
        queryParameters: {'symbol': widget.symbol, 'exchange': widget.exchange});
      final raw = _unwrap(response.data);
      if (!mounted) return;
      setState(() {
        _depth = raw is Map ? Map<String, dynamic>.from(raw) : {};
        _loading = false;
        _error = null;
      });
    } on DioException catch (error) {
      if (mounted) setState(() {
        _loading = false;
        _error = error.response?.data is Map
          ? ((error.response!.data as Map)['message'] ?? error.message ?? 'Market depth unavailable').toString()
          : (error.message ?? 'Market depth unavailable');
      });
    } catch (error) {
      if (mounted) setState(() { _loading = false; _error = error.toString(); });
    } finally {
      _inFlight = false;
    }
  }

  double _number(dynamic value) => value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
  String _price(dynamic value) => _number(value) > 0 ? _number(value).toStringAsFixed(2) : '—';
  String _quantity(dynamic value) => _number(value).toStringAsFixed(0);

  Widget _levelHeader(String side, Color color) => Expanded(child: Text(side,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: color, letterSpacing: .4)));

  Widget _levels(List<dynamic> levels, Color color, {required bool reverse}) {
    final rows = levels.whereType<Map>().take(5).toList();
    return Column(children: List.generate(5, (index) {
      final row = index < rows.length ? rows[index] : null;
      final price = row == null ? '—' : _price(row['price']);
      final qty = row == null ? '—' : _quantity(row['quantity']);
      return Container(
        height: 35,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: index.isEven ? Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .18) : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(children: [
          if (reverse) ...[
            Expanded(child: Text(qty, textAlign: TextAlign.start, style: const TextStyle(fontSize: 10, fontFeatures: []))),
            const SizedBox(width: 3),
            Expanded(child: Text(price, textAlign: TextAlign.end, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color))),
          ] else ...[
            Expanded(child: Text(price, textAlign: TextAlign.start, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color))),
            const SizedBox(width: 3),
            Expanded(child: Text(qty, textAlign: TextAlign.end, style: const TextStyle(fontSize: 10))),
          ],
        ]),
      );
    }));
  }

  @override
  Widget build(BuildContext context) {
    final bids = _depth['bids'] is List ? _depth['bids'] as List : <dynamic>[];
    final asks = _depth['asks'] is List ? _depth['asks'] as List : <dynamic>[];
    final status = (_depth['marketDataStatus'] ?? 'LOADING').toString();
    final live = status == 'LIVE';
    final bestBid = bids.isNotEmpty && bids.first is Map ? _number((bids.first as Map)['price']) : 0.0;
    final bestAsk = asks.isNotEmpty && asks.first is Map ? _number((asks.first as Map)['price']) : 0.0;
    final spread = bestBid > 0 && bestAsk > 0 ? bestAsk - bestBid : null;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(7, 10, 7, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('MARKET DEPTH', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: .35))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(color: (live ? Colors.green : Colors.orange).withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
            child: Text(live ? 'LIVE' : status.replaceAll('_', ' '), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: live ? Colors.green : Colors.orange)),
          ),
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Refresh market depth',
            onPressed: _inFlight ? null : _load, icon: const Icon(Icons.refresh_rounded, size: 16)),
        ]),
        Text('${widget.symbol} · ${widget.exchange}', maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        if (_loading && _depth.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else if (_error != null && _depth.isEmpty)
          Expanded(child: Center(child: Padding(padding: const EdgeInsets.all(8), child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: cs.error)))))
        else if (!live || (bids.isEmpty && asks.isEmpty))
          Expanded(child: Center(child: Padding(padding: const EdgeInsets.all(8), child: Text(
            status == 'BROKER_NOT_CONNECTED' ? 'Connect your supported broker to view live market depth.' :
            status == 'BROKER_NOT_SUPPORTED' ? 'Market depth is not supported by the connected broker.' :
            'Live market depth is currently unavailable for this symbol.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, height: 1.5),
          ))))
        else ...[
          Row(children: [_levelHeader('BID PRICE', Colors.green), _levelHeader('ASK PRICE', Colors.redAccent)]),
          const SizedBox(height: 4),
          Expanded(child: SingleChildScrollView(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _levels(bids, Colors.green, reverse: false)),
            const SizedBox(width: 5),
            Expanded(child: _levels(asks, Colors.redAccent, reverse: true)),
          ]))),
          const Divider(height: 12),
          Text(spread == null ? 'Spread: —' : 'Spread: ${spread.toStringAsFixed(2)}',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
        ],
      ]),
    );
  }
}
