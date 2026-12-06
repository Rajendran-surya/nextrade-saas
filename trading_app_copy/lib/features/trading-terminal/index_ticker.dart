import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../../core/services/storage_service.dart';

const _tickerGreen = Color(0xFF20B889);
const _tickerRed = Color(0xFFE45B68);
const _tickerGold = Color(0xFFD4AF37);

class IndexTicker extends StatefulWidget {
  const IndexTicker({super.key});

  @override
  State<IndexTicker> createState() => _IndexTickerState();
}

class _IndexTickerState extends State<IndexTicker> with SingleTickerProviderStateMixin {
  IO.Socket? _socket;
  final Map<String, Map<String, dynamic>> _quotes = {};
  String _status = 'CONNECTING';
  String? _error;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1350))
      ..repeat(reverse: true);
    _connect();
  }

  Future<void> _connect() async {
    try {
      const baseUrl = String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'http://localhost:4001',
      );
      final token = await StorageService.getAccessToken();
      if (!mounted) return;
      if (token == null || token.isEmpty) {
        setState(() {
          _status = 'LOGIN REQUIRED';
          _error = 'Sign in to view live index prices';
        });
        return;
      }
      final socket = IO.io(
        '$baseUrl/market-data',
        <String, dynamic>{
          'transports': ['websocket'],
          'autoConnect': false,
          'reconnection': true,
          'reconnectionDelay': 1500,
          'timeout': 10000,
          'auth': {'token': token},
        },
      );
      _socket = socket;
      socket.onConnect((_) {
        if (mounted) setState(() {
          _status = 'CONNECTING';
          _error = null;
        });
      });
      socket.on('market.status', (dynamic value) {
        final data = value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
        if (!mounted) return;
        setState(() {
          _status = (data['status'] ?? 'UNAVAILABLE').toString().toUpperCase();
          _error = data['message']?.toString();
        });
      });
      socket.on('market.tick', (dynamic value) {
        if (value is! Map) return;
        final tick = Map<String, dynamic>.from(value);
        final symbol = tick['symbol']?.toString();
        final ltp = tick['ltp'];
        if (symbol == null || ltp is! num || !mounted) return;
        setState(() {
          final previous = _quotes[symbol]?['ltp'];
          _quotes[symbol] = {
            ...tick,
            'previousLtp': previous is num ? previous : ltp,
            'direction': previous is num
                ? (ltp > previous ? 'UP' : ltp < previous ? 'DOWN' : 'FLAT')
                : 'FLAT',
          };
          _status = 'LIVE';
          _error = null;
        });
      });
      socket.onConnectError((dynamic error) {
        if (mounted) setState(() {
          _status = 'CONNECTING';
          _error = error?.toString();
        });
      });
      socket.onDisconnect((_) {
        if (mounted && _status == 'LIVE') setState(() => _status = 'RECONNECTING');
      });
      socket.connect();
    } catch (error) {
      if (mounted) setState(() {
        _status = 'UNAVAILABLE';
        _error = error.toString();
      });
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _socket?.dispose();
    _socket = null;
    super.dispose();
  }

  bool get _regularSessionOpen {
    final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final weekday = now.weekday >= DateTime.monday && now.weekday <= DateTime.friday;
    final minuteOfDay = now.hour * 60 + now.minute;
    return weekday && minuteOfDay >= (9 * 60 + 15) && minuteOfDay < (15 * 60 + 30);
  }

  String get _marketLabel {
    if (_status == 'LIVE') return 'LIVE MARKET';
    if (_status.contains('CLOSED')) return 'MARKET CLOSED';
    if (_status == 'LOGIN REQUIRED') return 'LOGIN REQUIRED';
    if (_status == 'RECONNECTING' || _status == 'CONNECTING') {
      return _regularSessionOpen ? 'CONNECTING' : 'MARKET CLOSED';
    }
    if (!_regularSessionOpen) return 'MARKET CLOSED';
    return 'DATA UNAVAILABLE';
  }

  Color get _marketColor => _status == 'LIVE'
      ? _tickerGreen
      : _marketLabel == 'MARKET CLOSED'
          ? _tickerGold
          : _tickerRed;

  String _price(dynamic value) => value is num
      ? value.toStringAsFixed(2).replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (match) => ',',
        )
      : '—';

  Widget _index(String symbol, String label, ColorScheme colors, {bool compact = false}) {
    final quote = _quotes[symbol];
    final ltp = quote?['ltp'];
    final previous = quote?['previousLtp'];
    final direction = quote?['direction']?.toString() ?? 'FLAT';
    final up = direction == 'UP';
    final down = direction == 'DOWN';
    final change = ltp is num && previous is num ? ltp - previous : null;
    final color = up ? _tickerGreen : down ? _tickerRed : colors.onSurfaceVariant;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeLabelColor = isDark ? const Color(0xFFB7C8E2) : const Color(0xFF526176);
    final badgePriceColor = isDark ? Colors.white : const Color(0xFF17263B);
    final badgeGradient = isDark
        ? [const Color(0xFF1B2B42), const Color(0xFF142238)]
        : [const Color(0xFFF8FAFE), const Color(0xFFEDF3FC)];
    return Expanded(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          final glow = .10 + (_pulse.value * .12);
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 9, vertical: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: badgeGradient,
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: (up ? _tickerGreen : down ? _tickerRed : const Color(0xFF6388C7))
                    .withValues(alpha: glow + .12),
              ),
              boxShadow: [
                BoxShadow(
                  color: (up ? _tickerGreen : down ? _tickerRed : const Color(0xFF6388C7))
                      .withValues(alpha: isDark ? glow : .035),
                  blurRadius: 10,
                  spreadRadius: .2,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: badgeLabelColor,
                      fontSize: compact ? 9 : 10, fontWeight: FontWeight.w900,
                      letterSpacing: .25)),
                ),
                const SizedBox(width: 7),
                Text(_price(ltp), style: TextStyle(
                  color: ltp == null ? colors.onSurfaceVariant : badgePriceColor,
                  fontSize: compact ? 10 : 12,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                )),
                if (!compact && (up || down)) ...[
                  const SizedBox(width: 4),
                  Icon(up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                    size: 13, color: color),
                ],
                if (!compact && change != null) ...[
                  const SizedBox(width: 3),
                  Text(change.toStringAsFixed(2), style: TextStyle(
                    color: color, fontSize: 9, fontWeight: FontWeight.w800,
                  )),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 520;
      final marketColor = _marketColor;
      return Container(
        height: 42,
        margin: EdgeInsets.fromLTRB(compact ? 3 : 8, 3, compact ? 3 : 8, 3),
        padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 8),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65)),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(children: [
          if (!compact) ...[
            Icon(Icons.show_chart_rounded, size: 15, color: marketColor),
            const SizedBox(width: 5),
          ],
          _index('NIFTY', compact ? 'NIFTY' : 'NIFTY 50', colors, compact: compact),
          _index('BANKNIFTY', 'BANK NIFTY', colors, compact: compact),
          const SizedBox(width: 4),
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) => Container(
              padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 7, vertical: 5),
              decoration: BoxDecoration(
                color: marketColor.withValues(alpha: .12 + (_pulse.value * .07)),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: marketColor.withValues(alpha: .35 + (_pulse.value * .25))),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(_marketLabel == 'MARKET CLOSED' ? Icons.lock_clock_rounded : Icons.circle,
                  size: 8, color: marketColor),
                const SizedBox(width: 4),
                Text(_marketLabel, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: compact ? 7 : 8, fontWeight: FontWeight.w900,
                    color: marketColor, letterSpacing: .15)),
              ]),
            ),
          ),
        ]),
      );
    });
  }
}
