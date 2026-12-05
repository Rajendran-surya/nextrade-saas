import 'package:flutter/material.dart';

class OrderPopup extends StatefulWidget {
  final String symbol;
  final String exchange;
  final String side;
  const OrderPopup({super.key, required this.symbol, required this.exchange, required this.side});

  @override
  State<OrderPopup> createState() => _OrderPopupState();
}

class _OrderPopupState extends State<OrderPopup> {
  String orderType = 'MARKET';
  String productType = 'MIS';
  String quantity = '1';
  String price = '';
  String triggerPrice = '';
  String remarks = '';
  bool loading = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: MediaQuery.of(context).viewInsets,
      child: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Order Entry', style: Theme.of(context).textTheme.titleLarge),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 12),
              Text('Symbol: ${widget.symbol}  ${widget.exchange}', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('Side: ${widget.side}', style: TextStyle(color: widget.side == 'BUY' ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
              const Divider(),
              DropdownButtonFormField<String>(
                value: orderType,
                decoration: const InputDecoration(labelText: 'Order Type'),
                items: ['MARKET', 'LIMIT', 'STOPLOSS'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => setState(() => orderType = v!),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: productType,
                decoration: const InputDecoration(labelText: 'Product Type'),
                items: ['MIS', 'CNC', 'NRML'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => setState(() => productType = v!),
              ),
              const SizedBox(height: 8),
              TextField(decoration: const InputDecoration(labelText: 'Quantity'), keyboardType: TextInputType.number, onChanged: (v) => quantity = v),
              const SizedBox(height: 8),
              if (orderType != 'MARKET') ...[
                TextField(decoration: const InputDecoration(labelText: 'Price'), keyboardType: TextInputType.number, onChanged: (v) => price = v),
                const SizedBox(height: 8),
              ],
              TextField(decoration: const InputDecoration(labelText: 'Trigger Price'), keyboardType: TextInputType.number, onChanged: (v) => triggerPrice = v),
              const SizedBox(height: 8),
              TextField(decoration: const InputDecoration(labelText: 'Remarks'), onChanged: (v) => remarks = v),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                      onPressed: loading ? null : () async {
                        setState(() => loading = true);
                        await Future.delayed(const Duration(seconds: 1));
                        setState(() => loading = false);
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Confirm'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Requires explicit confirmation before placing live orders.', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
          ),
        ),
      ),
    );
  }
}