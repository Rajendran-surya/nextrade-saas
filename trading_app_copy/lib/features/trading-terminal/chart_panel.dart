import 'package:flutter/material.dart';
import '../watchlists/widgets/order_popup.dart';

class ChartPanel extends StatefulWidget {
  final String symbol;
  final String exchange;
  const ChartPanel({super.key, required this.symbol, required this.exchange});

  @override
  State<ChartPanel> createState() => _ChartPanelState();
}

class _ChartPanelState extends State<ChartPanel> {
  String timeframe = '1m';

  void _openOrderPopup(String side) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => OrderPopup(symbol: widget.symbol, exchange: widget.exchange, side: side),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Text(widget.symbol, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const Spacer(),
              DropdownButton<String>(
                value: timeframe,
                items: ['1m', '3m', '5m', '15m', '1h', '1d'].map((tf) => DropdownMenuItem(value: tf, child: Text(tf))).toList(),
                onChanged: (v) => setState(() => timeframe = v!),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: Colors.grey.shade100,
            child: const Center(child: Text('Candlestick Chart (placeholder — integrate charting library)')),
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                  icon: const Icon(Icons.arrow_upward),
                  label: const Text('BUY'),
                  onPressed: () => _openOrderPopup('BUY'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  icon: const Icon(Icons.arrow_downward),
                  label: const Text('SELL'),
                  onPressed: () => _openOrderPopup('SELL'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}