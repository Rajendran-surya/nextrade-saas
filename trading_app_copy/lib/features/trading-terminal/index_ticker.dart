import 'dart:ui' show FontFeature;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../../core/services/storage_service.dart';

class IndexTicker extends StatefulWidget {
  const IndexTicker({super.key});

  @override
  State<IndexTicker> createState() => _IndexTickerState();
}

class _IndexTickerState extends State<IndexTicker> {
  IO.Socket? _socket;
  final Map<String, Map<String, dynamic>> _quotes = {};
  String _status = 'CONNECTING';
  String? _error;

  @override
  void initState() {
    super.initState();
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
          _status = (data['status'] ?? 'UNAVAILABLE').toString();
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
    _socket?.dispose();
    _socket = null;
    super.dispose();
  }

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
    final color = up
        ? const Color(0xFF20B889)
        : down
            ? const Color(0xFFE45B68)
            : colors.onSurfaceVariant;
    return Expanded(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: compact ? 9 : 10,
            fontWeight: FontWeight.w800,
            letterSpacing: .35,
          )),
          const SizedBox(width: 9),
          Text(_price(ltp), style: TextStyle(
            color: ltp == null ? colors.onSurfaceVariant : colors.onSurface,
            fontSize: compact ? 11 : 13,
            fontWeight: FontWeight.w900,
            fontFeatures: const [FontFeature.tabularFigures()],
          )),
          const SizedBox(width: 5),
          if (!compact && (up || down))
            Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 12, color: color),
          if (!compact && change != null)
            Text(change.toStringAsFixed(2), style: TextStyle(
              color: color, fontSize: 9, fontWeight: FontWeight.w700,
            )),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final live = _status == 'LIVE';
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 520;
      return Container(
        height: 42,
        margin: EdgeInsets.fromLTRB(compact ? 3 : 8, 3, compact ? 3 : 8, 3),
        padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 10),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65)),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(children: [
          if (!compact) ...[
            Icon(Icons.show_chart_rounded, size: 15,
              color: live ? const Color(0xFF20B889) : colors.onSurfaceVariant),
            const SizedBox(width: 7),
          ],
          _index('NIFTY', compact ? 'NIFTY' : 'NIFTY 50', colors, compact: compact),
          Container(width: 1, height: 22, color: Theme.of(context).dividerColor),
          _index('BANKNIFTY', compact ? 'BANK NIFTY' : 'BANK NIFTY', colors, compact: compact),
          if (!compact) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: (live ? const Color(0xFF20B889) : const Color(0xFFD5A64C)).withValues(alpha: .12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 6,
                  color: live ? const Color(0xFF20B889) : const Color(0xFFD5A64C)),
                const SizedBox(width: 5),
                Text(live ? 'LIVE' : _status,
                  style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900,
                    color: live ? const Color(0xFF20B889) : const Color(0xFFD5A64C))),
              ]),
            ),
          ],
        ]),
      );
    });
  }
}
