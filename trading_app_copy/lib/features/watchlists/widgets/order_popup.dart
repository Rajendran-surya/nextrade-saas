import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';

class OrderPopup extends StatefulWidget {
  final String symbol;
  final String exchange;
  final String side;
  const OrderPopup({super.key, required this.symbol, required this.exchange, required this.side});

  @override
  State<OrderPopup> createState() => _OrderPopupState();
}

class _OrderPopupState extends State<OrderPopup> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _price = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _quantity.dispose();
    _price.dispose();
    super.dispose();
  }

  String _errorMessage(DioException error) {
    final body = error.response?.data;
    if (body is Map) {
      final nested = body['error'];
      if (nested is Map && nested['message'] != null) return nested['message'].toString();
      if (body['message'] != null) return body['message'].toString();
    }
    return error.message ?? 'Unable to place paper order';
  }

  Future<void> _placePaperOrder() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ApiClient.instance.post('/api/v1/executions/orders', data: {
        'symbol': widget.symbol,
        'exchange': widget.exchange,
        'side': widget.side.toUpperCase(),
        'quantity': int.parse(_quantity.text.trim()),
        'price': double.parse(_price.text.trim()),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paper order filled and saved')));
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
      child: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Paper order entry', style: Theme.of(context).textTheme.titleLarge),
                    IconButton(icon: const Icon(Icons.close), onPressed: _loading ? null : () => Navigator.pop(context)),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Symbol: ${widget.symbol}  ${widget.exchange}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Side: ${widget.side.toUpperCase()}', style: TextStyle(color: buy ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.amber.withOpacity(.10), borderRadius: BorderRadius.circular(8)),
                  child: const Text('SIMULATION ONLY · This order is saved to your paper portfolio. No broker or live-money order is sent.', style: TextStyle(fontSize: 11)),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _quantity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Quantity'),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    return parsed == null || parsed <= 0 ? 'Enter a positive whole quantity' : null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Paper fill price'),
                  validator: (value) {
                    final parsed = double.tryParse(value?.trim() ?? '');
                    return parsed == null || parsed <= 0 ? 'Enter a positive paper price' : null;
                  },
                ),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: _loading ? null : () => Navigator.pop(context), child: const Text('Cancel'))),
                  const SizedBox(width: 12),
                  Expanded(child: ElevatedButton(
                    onPressed: _loading ? null : _placePaperOrder,
                    style: ElevatedButton.styleFrom(backgroundColor: buy ? Colors.green : Colors.red),
                    child: _loading
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Place paper order'),
                  )),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
