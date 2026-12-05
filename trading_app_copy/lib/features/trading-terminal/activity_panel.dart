import 'package:flutter/material.dart';

class ActivityPanel extends StatefulWidget {
  const ActivityPanel({super.key});
  @override
  State<ActivityPanel> createState() => _ActivityPanelState();
}

class _ActivityPanelState extends State<ActivityPanel> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Orders'),
            Tab(text: 'Positions'),
            Tab(text: 'Holdings'),
            Tab(text: 'Trades'),
            Tab(text: 'P&L'),
            Tab(text: 'Execution'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _ordersTab(),
              _positionsTab(),
              _holdingsTab(),
              _tradesTab(),
              _pnlTab(),
              _executionTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _ordersTab() => const Center(child: Text('Orders — connect to backend orders API'));
  Widget _positionsTab() => const Center(child: Text('Positions — connect to backend positions API'));
  Widget _holdingsTab() => const Center(child: Text('Holdings — connect to backend holdings API'));
  Widget _tradesTab() => const Center(child: Text('Trades — connect to backend trades API'));
  Widget _pnlTab() => const Center(child: Text('P&L — connect to backend P&L API'));
  Widget _executionTab() => const Center(child: Text('Execution Activity — master signal & per-account latency'));
}