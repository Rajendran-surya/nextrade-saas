import 'package:flutter/material.dart';

class WatchlistPanel extends StatefulWidget {
  const WatchlistPanel({super.key});
  @override
  State<WatchlistPanel> createState() => _WatchlistPanelState();
}

class _WatchlistPanelState extends State<WatchlistPanel> {
  final List<Map<String, dynamic>> symbols = [
    {'symbol': 'RELIANCE', 'ltp': 2845.30, 'change': 12.5, 'changePct': 0.44, 'bid': 2845.00, 'ask': 2845.60},
    {'symbol': 'TCS', 'ltp': 3950.75, 'change': -8.2, 'changePct': -0.21, 'bid': 3950.50, 'ask': 3951.00},
    {'symbol': 'INFY', 'ltp': 1560.40, 'change': 15.3, 'changePct': 0.99, 'bid': 1560.20, 'ask': 1560.60},
    {'symbol': 'HDFCBANK', 'ltp': 1620.10, 'change': -5.4, 'changePct': -0.33, 'bid': 1619.90, 'ask': 1620.30},
    {'symbol': 'ICICIBANK', 'ltp': 1180.60, 'change': 9.8, 'changePct': 0.84, 'bid': 1180.40, 'ask': 1180.80},
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search symbols',
              prefixIcon: Icon(Icons.search),
              isDense: true,
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Align(alignment: Alignment.centerLeft, child: Text('Watchlist', style: TextStyle(fontWeight: FontWeight.bold))),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: symbols.length,
            itemBuilder: (_, i) {
              final s = symbols[i];
              return ListTile(
                leading: const Icon(Icons.trending_up, size: 20),
                title: Text(s['symbol'], style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                subtitle: Text('${s['exchange'] ?? 'NSE'}  •  Bid ${s['bid']}  Ask ${s['ask']}'),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(s['ltp'].toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text('${s['change'] >= 0 ? '+' : ''}${s['change']} (${s['changePct']}%)',
                        style: TextStyle(color: s['change'] >= 0 ? Colors.green : Colors.red, fontSize: 11)),
                  ],
                ),
                onTap: () {},
              );
            },
          ),
        ),
      ],
    );
  }
}