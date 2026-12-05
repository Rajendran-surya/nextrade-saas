import 'dart:async';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../watchlists/widgets/order_popup.dart';

class ChartPanel extends StatefulWidget {
  final String symbol;
  final String exchange;
  final bool canTrade;
  final String? groupId;
  const ChartPanel({super.key, required this.symbol, required this.exchange, this.canTrade = false, this.groupId});
  @override
  State<ChartPanel> createState() => _ChartPanelState();
}

class _ChartPanelState extends State<ChartPanel> {
  Timer? _quoteTimer;
  bool _loading = true;
  bool _candlesLoading = true;
  String? _error;
  String? _candleError;
  String _interval = 'FIVE_MINUTE';
  Map<String, dynamic> _quote = {};
  List<Map<String, dynamic>> _candles = [];

  @override
  void initState() {
    super.initState();
    _loadQuote();
    _loadCandles();
    _quoteTimer = Timer.periodic(const Duration(seconds: 5), (_) => _loadQuote(silent: true));
  }
  @override
  void didUpdateWidget(covariant ChartPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol != widget.symbol || oldWidget.exchange != widget.exchange) {
      _loadQuote(); _loadCandles();
    }
  }
  @override
  void dispose() { _quoteTimer?.cancel(); super.dispose(); }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _loadQuote({bool silent = false}) async {
    if (!silent && mounted) setState(() { _loading = true; _error = null; });
    try {
      final response = await ApiClient.instance.get('/api/v1/market-data/quote',
        queryParameters: {'symbol': widget.symbol, 'exchange': widget.exchange});
      final data = _unwrap(response.data);
      if (mounted) setState(() { _quote = data is Map ? Map<String, dynamic>.from(data) : {}; _loading = false; _error = null; });
    } on DioException catch (error) {
      if (mounted) setState(() { _error = error.message ?? 'Quote request failed'; _loading = false; });
    }
  }

  Future<void> _loadCandles() async {
    if (mounted) setState(() { _candlesLoading = true; _candleError = null; });
    try {
      final response = await ApiClient.instance.get('/api/v1/market-data/candles',
        queryParameters: {'symbol': widget.symbol, 'exchange': widget.exchange, 'interval': _interval});
      final data = _unwrap(response.data);
      final raw = data is Map ? data['candles'] : null;
      if (!mounted) return;
      setState(() {
        _candles = raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
        _candlesLoading = false;
        if (data is Map && data['marketDataStatus'] == 'BROKER_NOT_CONNECTED') _candleError = 'Connect Angel One to load historical candles';
      });
    } on DioException catch (error) {
      if (mounted) setState(() { _candleError = error.message ?? 'Historical candles unavailable'; _candlesLoading = false; });
    }
  }

  void _openOrderPopup(String side) {
    if (widget.groupId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a trading group before placing a live order')));
      return;
    }
    showModalBottomSheet(context: context, isScrollControlled: true,
      builder: (_) => OrderPopup(symbol: widget.symbol, exchange: widget.exchange, side: side, groupId: widget.groupId!));
  }

  @override
  Widget build(BuildContext context) {
    final ltp = _quote['ltp'];
    final instrument = _quote['instrument'] is Map ? Map<String, dynamic>.from(_quote['instrument']) : <String, dynamic>{};
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.symbol, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text('${widget.exchange} · ${instrument['name'] ?? 'Instrument'}', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_loading ? '—' : ltp == null ? 'LTP unavailable' : '₹${ltp}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text(_quote['marketDataStatus'] == 'LIVE' ? 'LIVE · 5 sec refresh' : 'Broker not connected', style: TextStyle(fontSize: 10, color: _quote['marketDataStatus'] == 'LIVE' ? Colors.green : Colors.orange)),
          ]),
          IconButton(onPressed: _loadQuote, tooltip: 'Refresh LTP', icon: const Icon(Icons.refresh)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          const Text('Candles', style: TextStyle(fontWeight: FontWeight.bold)),
          const Spacer(),
          DropdownButton<String>(
            value: _interval,
            items: const [
              DropdownMenuItem(value: 'ONE_MINUTE', child: Text('1m')),
              DropdownMenuItem(value: 'FIVE_MINUTE', child: Text('5m')),
              DropdownMenuItem(value: 'FIFTEEN_MINUTE', child: Text('15m')),
              DropdownMenuItem(value: 'ONE_HOUR', child: Text('1h')),
              DropdownMenuItem(value: 'ONE_DAY', child: Text('1D')),
            ],
            onChanged: (value) { if (value != null) setState(() { _interval = value; }); _loadCandles(); },
          ),
        ]),
      ),
      Expanded(child: Container(
        margin: const EdgeInsets.all(12),
        width: double.infinity,
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
        child: _candlesLoading ? const Center(child: CircularProgressIndicator())
          : _candles.isEmpty ? Center(child: Text(_candleError ?? 'No historical candles available', style: TextStyle(color: Colors.grey.shade600)))
          : CustomPaint(painter: _CandlestickPainter(_candles), child: const SizedBox.expand()),
      )),
      if (widget.canTrade) ...[
        const Divider(),
        Padding(padding: const EdgeInsets.all(10), child: Row(children: [
          Expanded(child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            icon: const Icon(Icons.arrow_upward), label: const Text('LIVE BUY'),
            onPressed: () => _openOrderPopup('BUY'),
          )),
          const SizedBox(width: 8),
          Expanded(child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            icon: const Icon(Icons.arrow_downward), label: const Text('LIVE SELL'),
            onPressed: () => _openOrderPopup('SELL'),
          )),
        ])),
      ],
    ]);
  }
}

class _CandlestickPainter extends CustomPainter {
  final List<Map<String, dynamic>> candles;
  _CandlestickPainter(this.candles);

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) return;
    final lows = candles.map((e) => (e['low'] as num?)?.toDouble() ?? 0).toList();
    final highs = candles.map((e) => (e['high'] as num?)?.toDouble() ?? 0).toList();
    final minPrice = lows.reduce((a, b) => a < b ? a : b);
    final maxPrice = highs.reduce((a, b) => a > b ? a : b);
    final range = (maxPrice - minPrice).abs() < 0.000001 ? 1.0 : maxPrice - minPrice;
    const left = 8.0, right = 8.0, top = 12.0, bottom = 12.0;
    final plotWidth = size.width - left - right;
    final plotHeight = size.height - top - bottom;
    final grid = Paint()..color = Colors.grey.withValues(alpha: .25)..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = top + plotHeight * i / 4;
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
    }
    final step = plotWidth / candles.length;
    final bodyWidth = math.max(2.0, step * .58).toDouble();
    for (var i = 0; i < candles.length; i++) {
      final c = candles[i];
      final open = (c['open'] as num?)?.toDouble() ?? 0;
      final high = (c['high'] as num?)?.toDouble() ?? open;
      final low = (c['low'] as num?)?.toDouble() ?? open;
      final close = (c['close'] as num?)?.toDouble() ?? open;
      double y(double price) => top + (maxPrice - price) / range * plotHeight;
      final x = left + step * (i + .5);
      final rising = close >= open;
      final color = rising ? Colors.green : Colors.red;
      final wick = Paint()..color = color..strokeWidth = 1;
      canvas.drawLine(Offset(x, y(high)), Offset(x, y(low)), wick);
      final body = Paint()..color = color;
      final bodyTop = math.min(y(open), y(close)).toDouble();
      final bodyHeight = math.max(1.5, (y(open) - y(close)).abs()).toDouble();
      canvas.drawRect(Rect.fromLTWH(x - bodyWidth / 2, bodyTop, bodyWidth, bodyHeight), body);
    }
  }
  @override
  bool shouldRepaint(covariant _CandlestickPainter oldDelegate) => oldDelegate.candles != candles;
}
