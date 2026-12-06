import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/api/trading_service.dart';

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  final _service = TradingService();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _orders = [];

  dynamic _unwrap(dynamic value) {
    if (value is Response) value = value.data;
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  String _message(Object error) {
    if (error is DioException) {
      final body = error.response?.data;
      if (body is Map && body['error'] is Map) return body['error']['message']?.toString() ?? error.message ?? 'Request failed';
      if (body is Map && body['message'] != null) return body['message'].toString();
      return error.message ?? 'Request failed';
    }
    return error.toString();
  }

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final raw = _unwrap(await _service.getOrders());
      if (mounted) setState(() {
        _orders = raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = _message(e); _loading = false; });
    }
  }

  Future<void> _showBrokerResponse(dynamic raw, {required String action}) async {
    final payload = _unwrap(raw);
    final data = payload is Map ? Map<String, dynamic>.from(payload) : <String, dynamic>{'response': payload};
    final brokerResponse = data['brokerResponse'] ?? data;
    final pretty = const JsonEncoder.withIndent('  ').convert(brokerResponse);
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text('Angel One · $action response'),
      content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Status: ${data['status'] ?? 'RESPONSE_RECEIVED'}', style: const TextStyle(fontWeight: FontWeight.w800)),
          if (data['message'] != null) ...[const SizedBox(height: 6), Text(data['message'].toString())],
          if (data['brokerOrderId'] != null) ...[const SizedBox(height: 6), SelectableText('Broker order ID: ${data['brokerOrderId']}')],
          const SizedBox(height: 12), const Text('Raw broker response', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6), SelectableText(pretty, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
          const SizedBox(height: 8),
          const Text('This is the broker API acknowledgement. Refresh the broker Order Book to confirm the final order status.', style: TextStyle(fontSize: 11)),
        ],
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }

  Future<void> _modify(Map<String, dynamic> order) async {
    final quantity = TextEditingController(text: order['quantity']?.toString() ?? '1');
    final price = TextEditingController(text: order['price']?.toString() ?? '');
    final form = GlobalKey<FormState>();
    final save = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('Modify ${order['symbol'] ?? 'order'}'),
      content: SizedBox(width: 380, child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: quantity, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity'), validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Enter a valid quantity' : null),
        const SizedBox(height: 12),
        TextFormField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Price (leave blank to keep current)')),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Send modification')),
      ],
    ));
    if (save == true) {
      try {
        final payload = <String, dynamic>{'quantity': int.parse(quantity.text)};
        if (price.text.trim().isNotEmpty) payload['price'] = double.parse(price.text.trim());
        final response = await _service.modifyBrokerOrder(order['id'].toString(), payload);
        await _showBrokerResponse(response, action: 'Modify');
        await _load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
    quantity.dispose();
    price.dispose();
  }

  Future<void> _cancel(Map<String, dynamic> order) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Cancel broker order?'),
      content: Text('Send a cancellation request for ${order['symbol']} · ${order['brokerOrderId']}?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep order')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send cancel request')),
      ],
    ));
    if (yes == true) {
      try {
        final response = await _service.cancelBrokerOrder(order['id'].toString());
        await _showBrokerResponse(response, action: 'Cancel');
        await _load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'COMPLETE': case 'COMPLETED': case 'PAPER_FILLED': return const Color(0xFF20B889);
      case 'OPEN': case 'PENDING': case 'ACKNOWLEDGED': case 'SUBMITTED': case 'MODIFY_REQUESTED': case 'CANCEL_REQUESTED': return const Color(0xFFD7A84B);
      case 'REJECTED': case 'FAILED': case 'ERROR': return const Color(0xFFE45F70);
      case 'CANCELLED': return const Color(0xFF8A9AB2);
      default: return const Color(0xFF7198E8);
    }
  }

  Widget _badge(String status) {
    final color = _statusColor(status);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withOpacity(.28))),
      child: Text(status.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .4)));
  }

  Widget _orderCard(Map<String, dynamic> order) {
    final side = (order['side'] ?? '').toString().toUpperCase();
    final status = (order['status'] ?? 'UNKNOWN').toString();
    final account = order['brokerAccount'] is Map ? order['brokerAccount']['accountName']?.toString() : null;
    final isBrokerOrder = order['brokerOrderId'] != null && order['brokerAccountId'] != null;
    final canManage = isBrokerOrder && const {'ACKNOWLEDGED','SUBMITTED','OPEN','PENDING','PARTIAL','MODIFY_REQUESTED','CANCEL_REQUESTED'}.contains(status.toUpperCase());
    final sideColor = side == 'BUY' ? const Color(0xFF20B889) : const Color(0xFFE45F70);
    return Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(order['symbol']?.toString() ?? 'Unknown symbol', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900))),
          _badge(status),
        ]),
        const SizedBox(height: 9),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _badge(side),
          _badge(order['exchange']?.toString() ?? 'NSE'),
          Text('Qty ${order['quantity'] ?? '—'}', style: const TextStyle(fontSize: 11)),
          Text('Price ${order['price'] ?? 'Market'}', style: const TextStyle(fontSize: 11)),
        ]),
        const SizedBox(height: 7),
        Text('Account: ${account ?? (isBrokerOrder ? order['brokerAccountId'] : 'Paper / platform order')}',
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
        if (order['brokerOrderId'] != null)
          SelectableText('Broker order ID: ${order['brokerOrderId']}', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
        if (canManage) ...[
          const SizedBox(height: 10),
          Row(children: [
            OutlinedButton.icon(onPressed: () => _modify(order), icon: const Icon(Icons.edit_outlined, size: 15), label: const Text('Modify')),
            const SizedBox(width: 8),
            OutlinedButton.icon(onPressed: () => _cancel(order), icon: const Icon(Icons.cancel_outlined, size: 15), label: const Text('Cancel order'),
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE45F70))),
          ]),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Orders', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
          SizedBox(height: 4),
          Text('Broker acknowledgements, exchange status and order controls', style: TextStyle(fontSize: 11)),
        ])),
        IconButton(onPressed: _loading ? null : _load, tooltip: 'Refresh orders', icon: const Icon(Icons.refresh)),
      ]),
      const SizedBox(height: 14),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!), TextButton(onPressed: _load, child: const Text('Retry'))]))
        : _orders.isEmpty ? const Center(child: Text('No orders found. Broker orders appear here after the broker acknowledges them.'))
        : RefreshIndicator(onRefresh: _load, child: ListView.builder(itemCount: _orders.length, itemBuilder: (_, i) => _orderCard(_orders[i])))),
    ]),
  );
}
