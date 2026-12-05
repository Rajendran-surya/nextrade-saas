import 'dart:async';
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
  String? _error;
  Map<String, dynamic> _quote = {};

  @override
  void initState() {
    super.initState();
    _loadQuote();
    _quoteTimer = Timer.periodic(const Duration(seconds: 5), (_) => _loadQuote(silent: true));
  }

  @override
  void didUpdateWidget(covariant ChartPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol != widget.symbol || oldWidget.exchange != widget.exchange) _loadQuote();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _loadQuote({bool silent = false}) async {
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final response = await ApiClient.instance.get(
        '/api/v1/market-data/quote',
        queryParameters: {'symbol': widget.symbol, 'exchange': widget.exchange},
      );
      final data = _unwrap(response.data);
      if (mounted) setState(() {
        _quote = data is Map ? Map<String, dynamic>.from(data) : {};
        _loading = false;
        _error = null;
      });
    } on DioException catch (error) {
      if (mounted) setState(() { _error = error.message ?? 'Quote request failed'; _loading = false; });
    }
  }

  @override
  void dispose() { _quoteTimer?.cancel(); super.dispose(); }

  void _openOrderPopup(String side) {
    if (widget.groupId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a trading group before placing a live order')));
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => OrderPopup(symbol: widget.symbol, exchange: widget.exchange, side: side, groupId: widget.groupId!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ltp = _quote['ltp'];
    final instrument = _quote['instrument'] is Map ? Map<String, dynamic>.from(_quote['instrument']) : <String, dynamic>{};
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.symbol, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Text('${widget.exchange} · ${instrument['name'] ?? 'Instrument quote'}', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
            ])),
            IconButton(onPressed: _loading ? null : _loadQuote, tooltip: 'Refresh quote', icon: const Icon(Icons.refresh)),
          ]),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
          child: _loading
            ? const Center(child: LinearProgressIndicator())
            : _error != null
              ? Text(_error!, style: const TextStyle(color: Colors.redAccent))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(ltp == null ? 'Live price unavailable' : '₹${ltp.toString()}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(ltp == null ? 'Connect an Angel One account and import the scrip master.' : 'Angel One live quote · auto-refresh 5 sec', style: TextStyle(color: Colors.grey.shade600, fontSize: 10)),
                ]),
        ),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.show_chart, size: 42, color: Colors.grey.shade500),
                const SizedBox(height: 10),
                const Text('Historical chart feed not configured', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Text('Connect a market-data provider to display live candles and indicators.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
              ]),
            ),
          ),
        ),
        if (widget.canTrade) ...[
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Expanded(child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                icon: const Icon(Icons.arrow_upward),
                label: const Text('LIVE BUY'),
                onPressed: () => _openOrderPopup('BUY'),
              )),
              const SizedBox(width: 8),
              Expanded(child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                icon: const Icon(Icons.arrow_downward),
                label: const Text('LIVE SELL'),
                onPressed: () => _openOrderPopup('SELL'),
              )),
            ]),
          ),
        ],
      ],
    );
  }
}
