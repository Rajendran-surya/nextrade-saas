import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/api/trading_service.dart';

class OrderPopup extends StatefulWidget {
  final String symbol;
  final String exchange;
  final String side;
  final String groupId;
  const OrderPopup({super.key, required this.symbol, required this.exchange, required this.side, required this.groupId});
  @override
  State<OrderPopup> createState() => _OrderPopupState();
}

class _OrderPopupState extends State<OrderPopup> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _price = TextEditingController();
  bool _loading = false;
  String _orderType = 'MARKET';
  String _productType = 'INTRADAY';

  @override
  void dispose() { _quantity.dispose(); _price.dispose(); super.dispose(); }

  String _errorMessage(DioException error) {
    final body = error.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return error.message ?? 'Unable to submit live order';
  }

  Future<void> _placeLiveOrder() async {
    if (!_formKey.currentState!.validate()) return;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Confirm LIVE broker order'),
      content: Text('This sends a REAL ${widget.side} order to every enabled, authenticated Angel One account in this trading group. This can use real money. Continue?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm live order')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    final requestKey = '${DateTime.now().microsecondsSinceEpoch}-${widget.groupId.substring(0, widget.groupId.length > 8 ? 8 : widget.groupId.length)}';
    try {
      final result = await TradingService().placeLiveGroupOrder({
        'groupId': widget.groupId,
        'symbol': widget.symbol,
        'exchange': widget.exchange,
        'side': widget.side.toUpperCase(),
        'quantity': int.parse(_quantity.text.trim()),
        'orderType': _orderType,
        'productType': _productType,
        if (_orderType != 'MARKET') 'price': double.parse(_price.text.trim()),
        'confirmLive': true,
        'idempotencyKey': requestKey,
      });
      if (!mounted) return;
      final responseData = result is Response ? result.data : result;\n      final raw = responseData is Map && responseData['data'] is Map ? responseData['data'] : responseData;
      final submitted = raw is Map ? raw['submitted'] ?? 0 : 0;
      final failed = raw is Map ? raw['failed'] ?? 0 : 0;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Live order requests submitted: $submitted · Failed: $failed')));
      Navigator.pop(context, true);
    } on DioException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_errorMessage(error))));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final buy = widget.side.toUpperCase() == 'BUY';
    return Padding(
      padding: MediaQuery.of(context).viewInsets,
      child: SingleChildScrollView(child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(key: _formKey, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Live order entry', style: Theme.of(context).textTheme.titleLarge)),
            IconButton(onPressed: _loading ? null : () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
          Text('Group: ${widget.groupId}', style: const TextStyle(fontSize: 11)),
          Text('Symbol: ${widget.symbol} · ${widget.exchange}', style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('Side: ${widget.side.toUpperCase()}', style: TextStyle(color: buy ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Container(
            width: double.infinity, padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.red.withOpacity(.08), borderRadius: BorderRadius.circular(8)),
            child: const Text('LIVE TRADING · Orders will be sent to enabled child broker accounts in this group. Real funds may be used. Verify account, symbol, quantity and order type before confirming.', style: TextStyle(fontSize: 11)),
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _quantity, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity'),
            validator: (v) { final n = int.tryParse(v?.trim() ?? ''); return n == null || n <= 0 ? 'Enter a positive whole quantity' : null; }),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _orderType, decoration: const InputDecoration(labelText: 'Order type'),
            items: const [DropdownMenuItem(value: 'MARKET', child: Text('Market')), DropdownMenuItem(value: 'LIMIT', child: Text('Limit'))],
            onChanged: _loading ? null : (v) => setState(() => _orderType = v ?? 'MARKET'),
          ),
          if (_orderType == 'LIMIT') ...[
            const SizedBox(height: 10),
            TextFormField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Limit price'),
              validator: (v) { if (_orderType == 'MARKET') return null; final n = double.tryParse(v?.trim() ?? ''); return n == null || n <= 0 ? 'Enter a positive price' : null; }),
          ],
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _productType, decoration: const InputDecoration(labelText: 'Product type'),
            items: const [DropdownMenuItem(value: 'INTRADAY', child: Text('Intraday')), DropdownMenuItem(value: 'DELIVERY', child: Text('Delivery'))],
            onChanged: _loading ? null : (v) => setState(() => _productType = v ?? 'INTRADAY'),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _loading ? null : () => Navigator.pop(context), child: const Text('Cancel'))),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton(
              onPressed: _loading ? null : _placeLiveOrder,
              style: ElevatedButton.styleFrom(backgroundColor: buy ? Colors.green : Colors.red),
              child: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Review live order'),
            )),
          ]),
        ])),
      )),
    );
  }
}
