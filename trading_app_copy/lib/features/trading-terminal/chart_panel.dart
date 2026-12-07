import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:candle_chart/candle_chart.dart';
import '../../core/api/api_client.dart';
import '../watchlists/widgets/order_popup.dart';

class ChartPanel extends StatefulWidget {
  final String symbol;
  final String exchange;
  final bool canTrade;
  final String? groupId;
  final List<Map<String, dynamic>> childAccounts;
  final VoidCallback? onOrderSubmitted;
  const ChartPanel({super.key, required this.symbol, required this.exchange, this.canTrade = false, this.groupId, this.childAccounts = const [], this.onOrderSubmitted});
  @override
  State<ChartPanel> createState() => _ChartPanelState();
}

class _ChartPanelState extends State<ChartPanel> {
  Timer? _quoteTimer;
  bool _loading = true;
  bool _quoteRequestInFlight = false;
  bool _quoteRefreshPending = false;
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
      setState(() {
        _quote = {};
        _candles = [];
        _loading = true;
        _candlesLoading = true;
        _error = null;
        _candleError = null;
      });
      _loadQuote();
      _loadCandles();
    }
  }
  @override
  void dispose() { _quoteTimer?.cancel(); super.dispose(); }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  String _apiMessage(DioException error) {
    final body = error.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return error.message ?? 'Market data request failed';
  }

  Future<void> _loadQuote({bool silent = false}) async {
    if (_quoteRequestInFlight) { _quoteRefreshPending = true; return; }
    _quoteRequestInFlight = true;
    if (!silent && mounted) setState(() { _loading = true; _error = null; });
    try {
      final requestedSymbol = widget.symbol;
      final requestedExchange = widget.exchange;
      final response = await ApiClient.instance.get('/api/v1/market-data/quote',
        queryParameters: {'symbol': requestedSymbol, 'exchange': requestedExchange});
      final data = _unwrap(response.data);
      if (!mounted || requestedSymbol != widget.symbol || requestedExchange != widget.exchange) return;
      if (mounted) setState(() {
        _quote = data is Map ? Map<String, dynamic>.from(data) : {};
        _mergeLivePriceIntoCandles();
        _loading = false;
        _error = null;
      });
    } on DioException catch (error) {
      if (mounted) setState(() { _error = _apiMessage(error); _loading = false; });
    } finally {
      _quoteRequestInFlight = false;
      if (_quoteRefreshPending && mounted) {
        _quoteRefreshPending = false;
        _loadQuote(silent: true);
      }
    }
  }

  Future<void> _loadCandles() async {
    final requestedSymbol = widget.symbol;
    final requestedExchange = widget.exchange;
    final requestedInterval = _interval;
    if (mounted) setState(() { _candlesLoading = _candles.isEmpty; _candleError = null; });
    try {
      final response = await ApiClient.instance.get('/api/v1/market-data/candles',
        queryParameters: {'symbol': requestedSymbol, 'exchange': requestedExchange, 'interval': requestedInterval});
      final data = _unwrap(response.data);
      final raw = data is Map ? data['candles'] : null;
      if (!mounted || requestedSymbol != widget.symbol || requestedExchange != widget.exchange || requestedInterval != _interval) return;
      setState(() {
        _candles = raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
        _candlesLoading = false;
        if (data is Map && data['marketDataStatus'] == 'BROKER_NOT_CONNECTED') _candleError = 'Connect Angel One to load historical candles';
        _mergeLivePriceIntoCandles();
      });
    } on DioException catch (error) {
      if (mounted && requestedSymbol == widget.symbol && requestedExchange == widget.exchange && requestedInterval == _interval) {
        setState(() { _candleError = _apiMessage(error); _candlesLoading = false; });
      }
    }
  }

  bool get _hasFreshLiveQuote {
    if (_quote['marketDataStatus'] != 'LIVE') return false;
    final rawTimestamp = _quote['timestamp'];
    if (rawTimestamp == null) return false;
    final timestamp = DateTime.tryParse(rawTimestamp.toString());
    if (timestamp == null) return false;
    return DateTime.now().difference(timestamp.toLocal()).abs() <= const Duration(seconds: 90);
  }

  // Angel One supplies historical OHLCV bars and live LTP separately. While
  // the market is streaming, merge each genuine broker LTP into the active
  // interval candle so the visible chart moves without re-downloading history.
  // Tick-built volume is intentionally not fabricated; the broker's historical
  // volume is retained when available.
  void _mergeLivePriceIntoCandles() {
    final ltp = (_quote['ltp'] as num?)?.toDouble();
    if (!_hasFreshLiveQuote || ltp == null || ltp <= 0 || _candles.isEmpty) return;
    final now = _epochMillis(_quote['timestamp'], DateTime.now().millisecondsSinceEpoch);
    final intervalMs = _chartDuration.inMilliseconds;
    final bucket = (now ~/ intervalMs) * intervalMs;
    final rows = _candles.map((row) => Map<String, dynamic>.from(row)).toList();
    final last = rows.last;
    final lastTime = _epochMillis(last['timestamp'] ?? last['time'] ?? last['date'] ?? last['datetime'], 0);
    final lastBucket = (lastTime ~/ intervalMs) * intervalMs;
    if (lastBucket == bucket) {
      final oldHigh = (last['high'] as num?)?.toDouble() ?? ltp;
      final oldLow = (last['low'] as num?)?.toDouble() ?? ltp;
      last['high'] = oldHigh > ltp ? oldHigh : ltp;
      last['low'] = oldLow < ltp ? oldLow : ltp;
      last['close'] = ltp;
    } else if (bucket > lastBucket) {
      final previousClose = (last['close'] as num?)?.toDouble() ?? ltp;
      rows.add({
        'timestamp': DateTime.fromMillisecondsSinceEpoch(bucket).toIso8601String(),
        'open': previousClose,
        'high': previousClose > ltp ? previousClose : ltp,
        'low': previousClose < ltp ? previousClose : ltp,
        'close': ltp,
        'volume': 0,
        'isLiveTickBar': true,
      });
    }
    _candles = rows;
  }

  Duration get _chartDuration => switch (_interval) {
    'ONE_MINUTE' => const Duration(minutes: 1),
    'FIVE_MINUTE' => const Duration(minutes: 5),
    'FIFTEEN_MINUTE' => const Duration(minutes: 15),
    'ONE_HOUR' => const Duration(hours: 1),
    'ONE_DAY' => const Duration(days: 1),
    _ => const Duration(minutes: 5),
  };

  int _epochMillis(dynamic value, int fallback) {
    if (value is num) {
      final number = value.toInt();
      return number.abs() < 100000000000 ? number * 1000 : number;
    }
    if (value != null) {
      final parsed = DateTime.tryParse(value.toString());
      if (parsed != null) return parsed.millisecondsSinceEpoch;
    }
    return fallback;
  }

  List<ChartCandle> get _chartCandles {
    final intervalMs = _chartDuration.inMilliseconds;
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = <ChartCandle>[];
    for (var i = 0; i < _candles.length; i++) {
      final row = _candles[i];
      final timestamp = _epochMillis(row['timestamp'] ?? row['time'] ?? row['date'] ?? row['datetime'],
        now - (_candles.length - i) * intervalMs);
      final open = (row['open'] as num?)?.toDouble();
      final high = (row['high'] as num?)?.toDouble();
      final low = (row['low'] as num?)?.toDouble();
      final close = (row['close'] as num?)?.toDouble();
      if (open == null || high == null || low == null || close == null) continue;
      rows.add(ChartCandle(timestamp: timestamp, endTimestamp: timestamp + intervalMs - 1,
        open: open, high: high, low: low, close: close,
        volume: (row['volume'] as num?)?.toDouble() ?? 0));
    }
    rows.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return rows;
  }

  Widget _interactiveChart() {
    final candles = _chartCandles;
    if (candles.isEmpty) return Center(child: Text(_candleError ?? 'Historical candles are not available'));
    return TradingChart(
      candles: candles, lines: const [], orderLines: const [], positions: const [],
      style: const ChartStyle(),
      indicators: const [
        ChartEma(period: 20, color: Color(0xFFF2B84B)),
        ChartVolume(label: 'Volume'),
        ChartRsi(color: Color(0xFF9B8AFB), label: 'RSI 14'),
      ],
      interval: _chartDuration, viewConfig: const ChartViewConfig(),
      viewResetKey: '${widget.symbol}-$_interval',
      formatPrice: (price) => price.toStringAsFixed(2),
      onPointerDownInChart: (position, priceAxis, timeAxis, isMobile) {},
      onPointerDownOutsideChart: () {},
      onDragUpdate: (delta, coordinate, priceAxis) => false,
      onDragEnd: () async {},
    );
  }

  Future<void> _openFullChart() async {
    await showDialog<void>(context: context, builder: (dialogContext) => Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(title: Text('${widget.symbol} · $_interval'), actions: [
          IconButton(tooltip: 'Close chart', onPressed: () => Navigator.of(dialogContext).pop(),
            icon: const Icon(Icons.close_rounded)),
        ]),
        body: SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: _interactiveChart())),
      ),
    ));
  }

  Future<void> _showOrderSuccess() async {
    if (!mounted) return;
    showDialog<void>(context: context, barrierDismissible: false, builder: (successContext) => Dialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 28), child: Column(mainAxisSize: MainAxisSize.min, children: [
        TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 900), curve: Curves.easeOutBack,
          builder: (context, value, child) => Transform.translate(offset: Offset(0, -34 * value), child: Transform.scale(scale: .65 + .35 * value, child: Opacity(opacity: value.clamp(0, 1), child: child))),
          child: const Text('🚀', style: TextStyle(fontSize: 58))),
        const SizedBox(height: 14),
        const Text('Order submitted successfully', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 7),
        Text('Angel One acknowledged the order. Check Orders for its latest status.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, height: 1.5)),
      ])),
    ));
    await Future.delayed(const Duration(milliseconds: 2200));
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _openOrderPopup(String side) async {
    if (widget.groupId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a trading group before placing a live order')));
      return;
    }
    var dragOffset = Offset.zero;
    final submitted = await showDialog<bool>(context: context, barrierDismissible: false, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => Transform.translate(
        offset: dragOffset,
        child: Dialog(
          insetPadding: const EdgeInsets.all(20),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520, maxHeight: 760),
            child: OrderPopup(
              symbol: widget.symbol, exchange: widget.exchange, side: side, groupId: widget.groupId!,
              childAccounts: widget.childAccounts,
              defaultPrice: (_quote['ltp'] as num?)?.toDouble(),
              onDragUpdate: (delta) => setDialogState(() => dragOffset += delta),
            )),
        ),
      )),
    );
    if (submitted == true) {
      widget.onOrderSubmitted?.call();
      await _showOrderSuccess();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ltp = _quote['ltp'];
    final instrument = _quote['instrument'] is Map ? Map<String, dynamic>.from(_quote['instrument']) : <String, dynamic>{};
    final live = _hasFreshLiveQuote;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.symbol, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: .1)),
                const SizedBox(height: 3),
                Text('${widget.exchange}  ·  ${instrument['name'] ?? 'Equity instrument'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
              ])),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(color: (live ? Colors.green : Colors.orange).withValues(alpha: .12), borderRadius: BorderRadius.circular(30)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, size: 7, color: live ? Colors.green : Colors.orange),
                  const SizedBox(width: 6),
                  Text(live ? 'LIVE' : ltp != null ? 'LAST PRICE' : 'OFFLINE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: live ? Colors.green : Colors.orange, letterSpacing: .4)),
                ]),
              ),
              IconButton(onPressed: _loading ? null : _loadQuote, tooltip: 'Refresh quote', icon: const Icon(Icons.refresh)),
            ]),
            const SizedBox(height: 7),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LAST TRADED PRICE', style: TextStyle(fontSize: 11, letterSpacing: .7, color: Theme.of(context).hintColor, fontWeight: FontWeight.w800)),
                const SizedBox(height: 1),
                Text(_loading && ltp == null ? 'Loading…' : ltp == null ? '—' : '₹${ltp}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -.4)),
              ])),
              Text(live ? 'Auto refresh · 5 sec' : (_error ?? 'Connect broker for live quotes'), textAlign: TextAlign.end, style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
            ]),
          ]),
        ),
        const SizedBox(height: 7),
        LayoutBuilder(builder: (context, _) {
          return Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('PRICE ACTION', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.1)),
              ),
              IconButton(tooltip: 'Open full-screen chart', visualDensity: VisualDensity.compact,
                onPressed: _candles.isEmpty ? null : _openFullChart, icon: const Icon(Icons.fullscreen_rounded, size: 20)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: (live ? Colors.green : cs.primary).withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  live ? 'LIVE · ${_candles.length} BARS' : '${_candles.length} BARS',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .25,
                    color: live ? Colors.green : cs.primary),
                ),
              ),
              DropdownButtonHideUnderline(child: DropdownButton<String>(
                value: _interval,
                isDense: true,
                borderRadius: BorderRadius.circular(12),
                items: const [
                  DropdownMenuItem(value: 'ONE_MINUTE', child: Text('1 min')),
                  DropdownMenuItem(value: 'FIVE_MINUTE', child: Text('5 min')),
                  DropdownMenuItem(value: 'FIFTEEN_MINUTE', child: Text('15 min')),
                  DropdownMenuItem(value: 'ONE_HOUR', child: Text('1 hour')),
                  DropdownMenuItem(value: 'ONE_DAY', child: Text('1 day')),
                ],
                onChanged: (value) { if (value != null) setState(() { _interval = value; _candles = []; _candlesLoading = true; }); _loadCandles(); },
              )),
            ],
          );
        }),
        const SizedBox(height: 3),
        Expanded(child: Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .55))),
          clipBehavior: Clip.antiAlias,
          child: _candlesLoading ? const Center(child: CircularProgressIndicator())
            : _candles.isEmpty ? Center(child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.candlestick_chart_rounded, size: 34, color: Theme.of(context).hintColor),
                  const SizedBox(height: 8),
                  Text(_candleError ?? 'Historical candles are not available', textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                  if (_candleError != null) TextButton.icon(onPressed: _loadCandles,
                    icon: const Icon(Icons.refresh, size: 16), label: const Text('Retry')),
                ]),
              )) : _interactiveChart(),
        )),
        if (widget.canTrade) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF168653), padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              icon: const Icon(Icons.trending_up), label: const Text('BUY'),
              onPressed: () => _openOrderPopup('BUY'),
            )),
            const SizedBox(width: 10),
            Expanded(child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC43D4B), padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              icon: const Icon(Icons.trending_down), label: const Text('SELL'),
              onPressed: () => _openOrderPopup('SELL'),
            )),
          ]),
        ],
      ]),
    );
  }
}

