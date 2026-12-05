import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/trading_service.dart';

class BrokerAccountListPage extends ConsumerStatefulWidget {
  const BrokerAccountListPage({super.key});
  @override
  ConsumerState<BrokerAccountListPage> createState() => _BrokerAccountListPageState();
}

class _BrokerAccountListPageState extends ConsumerState<BrokerAccountListPage> {
  List<dynamic> accounts = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await TradingService().getBrokerAccounts();
    setState(() {
      accounts = (res['data'] ?? []) as List;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Broker Accounts')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: accounts.length,
              itemBuilder: (_, i) {
                final a = accounts[i];
                return ListTile(
                  title: Text('${a['accountName'] ?? ''} (${a['clientId']})'),
                  subtitle: Text('${a['broker']?['code'] ?? ''}  •  ${a['accountType']}  •  ${a['authStatus']}'),
                  trailing: Switch(
                    value: a['authStatus'] == 'AUTHENTICATED',
                    onChanged: (v) => TradingService().connectBrokerAccount(a['id']),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () {},
      ),
    );
  }
}