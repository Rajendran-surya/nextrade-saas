import 'package:flutter/material.dart';
import '../watchlists/watchlist_panel.dart';
import 'chart_panel.dart';
import 'activity_panel.dart';

class TerminalPage extends StatefulWidget {
  final bool canTrade;
  const TerminalPage({super.key, this.canTrade = false});

  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends State<TerminalPage> {
  String selectedSymbol = 'RELIANCE';
  String selectedExchange = 'NSE';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 900;
        if (isWide) {
          return Row(
            children: [
              SizedBox(
                width: 300,
                child: WatchlistPanel(
                  canTrade: widget.canTrade,
                  onSymbolSelected: (symbol, exchange) => setState(() {
                    selectedSymbol = symbol;
                    selectedExchange = exchange;
                  }),
                ),
              ),
              Expanded(flex: 2, child: ChartPanel(symbol: selectedSymbol, exchange: selectedExchange, canTrade: widget.canTrade)),
              const SizedBox(width: 340, child: ActivityPanel()),
            ],
          );
        }
        return Column(
          children: [
            Expanded(
              flex: 1,
              child: WatchlistPanel(
                canTrade: widget.canTrade,
                onSymbolSelected: (symbol, exchange) => setState(() {
                  selectedSymbol = symbol;
                  selectedExchange = exchange;
                }),
              ),
            ),
            Expanded(flex: 2, child: ChartPanel(symbol: selectedSymbol, exchange: selectedExchange)),
            const Expanded(flex: 1, child: ActivityPanel()),
          ],
        );
      },
    );
  }
}
