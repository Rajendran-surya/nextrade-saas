import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/api/trading_service.dart';

class OrderPopup extends StatefulWidget {
  final String symbol;
  final String exchange;
  final String side;
  final String groupId;
  final List<Map<String, dynamic>> childAccounts;
  final double? defaultPrice;
  final ValueChanged<Offset>? onDragUpdate;
  const OrderPopup({super.key, required this.symbol, required this.exchange, required this.side, required this.groupId, this.childAccounts = const [], this.defaultPrice, this.onDragUpdate});
  @override
  State<OrderPopup> createState() => _OrderPopupState();
}

class _OrderPopupState extends State<OrderPopup> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _price = TextEditingController();
  bool _loading = false;
  bool _instrumentLoading = true;
  bool _instrumentFound = false;
  int _lotSize = 1;
  String? _instrumentName;
  String? _resultText;
  String? _selectedBrokerAccountId;
  String _orderType = 'MARKET';
  late String _productType;

  @override
  void initState() {
    super.initState();
    _productType = const ['NFO', 'BFO', 'MCX'].contains(widget.exchange.toUpperCase()) ? 'CARRYFORWARD' : 'INTRADAY';
    _price.text = widget.defaultPrice != null && widget.defaultPrice! > 0 ? widget.defaultPrice!.toStringAsFixed(2) : '';
    _loadInstrumentDefaults();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Response) return _unwrap(value.data);
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _loadInstrumentDefaults() async {
    try {
      final raw = _unwrap(await TradingService().searchInstruments(widget.symbol, exchange: widget.exchange));
      final rows = raw is List ? raw.whereType<Map>().toList() : <Map>[];
      Map? instrument;
      for (final row in rows) {
        final tradingSymbol = (row['tradingSymbol'] ?? '').toString().toUpperCase();
        final symbol = (row['symbol'] ?? '').toString().toUpperCase();
        if (tradingSymbol == widget.symbol.toUpperCase() || symbol == widget.symbol.toUpperCase()) {
          instrument = row;
          break;
        }
      }
      // Never apply another contract's lot size when an exact symbol match is unavailable.
      final lot = int.tryParse(instrument?['lotSize']?.toString() ?? '') ?? 1;
      if (!mounted) return;
      setState(() {
        _instrumentFound = instrument != null;
        _lotSize = instrument != null && lot > 0 ? lot : 1;
        _instrumentName = instrument?['name']?.toString();
        _quantity.text = _lotSize.toString();
        _instrumentLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _instrumentLoading = false);
    }
  }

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
    // The final Place LIVE button is the explicit user confirmation. Do not
    // insert a second confirmation dialog between the order ticket and API call.
    setState(() { _loading = true; _resultText = null; });
    final requestKey = '${DateTime.now().microsecondsSinceEpoch}-${widget.groupId.substring(0, widget.groupId.length > 8 ? 8 : widget.groupId.length)}';
    try {
      final result = await TradingService().placeLiveGroupOrder({
        'groupId': widget.groupId,
        if (_selectedBrokerAccountId != null) 'brokerAccountId': _selectedBrokerAccountId,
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
      final responseData = result is Response ? result.data : result;
      final raw = responseData is Map && responseData['data'] is Map ? responseData['data'] : responseData;
      final submitted = raw is Map ? raw['submitted'] ?? 0 : 0;
      final failed = raw is Map ? raw['failed'] ?? 0 : 0;
      final results = raw is Map && raw['results'] is List ? (raw['results'] as List) : <dynamic>[];
      final lines = <String>[];
      var brokerConfirmed = 0;
      var rejected = 0;
      var pending = 0;
      var brokerAccepted = 0;
      for (final item in results) {
        if (item is! Map) { lines.add(item.toString()); continue; }
        final account = (item['accountName'] ?? item['accountId'] ?? 'Broker account').toString();
        final status = (item['status'] ?? 'UNKNOWN').toString().toUpperCase();
        final orderId = item['brokerOrderId']?.toString();
        final message = (item['message'] ?? '').toString();
        final response = item['brokerResponse'];
        final brokerPayload = response is Map ? response['brokerResponse'] : null;
        final brokerSuccess = brokerPayload is Map && brokerPayload['status'] == true;
        final accepted = (status == 'BROKER_ACKNOWLEDGED' || status == 'BROKER_ACCEPTED' || status == 'BROKER_CONFIRMED') && brokerSuccess && orderId != null && orderId.isNotEmpty;
        if (accepted) {
          brokerAccepted++;
          if (status == 'BROKER_CONFIRMED' && item['orderBookVerified'] == true) {
            brokerConfirmed++;
            lines.add('BROKER CONFIRMED · $account\nAngel One order ID: $orderId\n$message');
          } else {
            pending++;
            lines.add('BROKER ACKNOWLEDGED · $account\nAngel One order ID: $orderId\n$message\nOrder Book verification is still pending.');
          }
          if (response != null) lines.add('Actual broker response: $response');
        } else if (status == 'FAILED') {
          rejected++;
          lines.add('FAILED · $account\n${message.isEmpty ? 'Broker did not return a valid order ID. Check the Angel One order book before retrying.' : message}');
          if (item['errorCode'] != null) lines.add('Broker HTTP error code: ${item['errorCode']}');
          if (response != null) lines.add('Actual broker error response: $response');
        } else {
          pending++;
          lines.add('ANGEL ONE RESPONSE RECEIVED · $account\nStatus: $status${orderId == null || orderId.isEmpty ? '' : '\nAngel One order ID: $orderId'}\n${message.isEmpty ? 'Broker response received. Verify the order in Angel One Order Book before retrying.' : message}');
          if (response != null) lines.add('Actual Angel One HTTP response: $response');
        }
      }
      if (brokerAccepted > 0 && rejected == 0 && brokerAccepted == results.length && results.isNotEmpty) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _resultText = 'ANGEL ONE RESPONSE  ·  Broker confirmed $brokerConfirmed  ·  Not verified $pending  ·  Failed $rejected'
            '${lines.isEmpty ? '\nNo per-account response was returned by the server.' : '\n\n${lines.join('\n\n')}'}'
            '\n\nOnly BROKER CONFIRMED means the order was found in Angel One Order Book. This does not mean it was filled; check the broker status for COMPLETE or REJECTED.';
      });
    } on DioException catch (error) {
      if (mounted) setState(() => _resultText = 'BROKER REQUEST FAILED\n${_errorMessage(error)}\nActual API response: ${error.response?.data ?? 'No HTTP response received'}\n\nCheck the Angel One order book before retrying.');
    } catch (error) {
      if (mounted) setState(() => _resultText = 'ORDER REQUEST ERROR\n$error\n\nCheck the Angel One order book before retrying.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final buy = widget.side.toUpperCase() == 'BUY';
    return Transform.translate(
      offset: Offset.zero,
      child: Padding(
        padding: MediaQuery.of(context).viewInsets,
        child: SingleChildScrollView(child: Padding(
        padding: const EdgeInsets.all(26),
        child: Form(key: _formKey, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onPanUpdate: (details) => widget.onDragUpdate?.call(details.delta),
            child: Row(children: [
            const Icon(Icons.drag_indicator_rounded, size: 19),
            const SizedBox(width: 6),
            Expanded(child: Text('Live order ticket', style: Theme.of(context).textTheme.titleLarge)),
            IconButton(onPressed: _loading ? null : () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ])),
          Text('GROUP  ·  ${widget.groupId}', style: TextStyle(fontSize: 10, letterSpacing: 1, color: Theme.of(context).hintColor, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            value: _selectedBrokerAccountId,
            decoration: const InputDecoration(labelText: 'Execution target', helperText: 'Choose all enabled child accounts or send only to one child account'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('All enabled child accounts')),
              ...widget.childAccounts.map((account) => DropdownMenuItem<String?>(
                value: account['id']?.toString(),
                child: Text('${account['accountName'] ?? account['clientId'] ?? 'Child account'} · ${account['broker'] is Map ? account['broker']['displayName'] ?? account['broker']['name'] ?? '' : ''}', overflow: TextOverflow.ellipsis),
              )),
            ],
            onChanged: _loading ? null : (value) => setState(() => _selectedBrokerAccountId = value),
          ),
          Text('${widget.symbol}  ·  ${widget.exchange}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: .2)),
          if (_instrumentName != null) Text(_instrumentName!, style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
          Text('Side: ${widget.side.toUpperCase()}', style: TextStyle(color: buy ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
          const SizedBox(height: 22),
          Container(
            width: double.infinity, padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.red.withOpacity(.08), borderRadius: BorderRadius.circular(14)),
            child: Text(_selectedBrokerAccountId == null
              ? 'LIVE TRADING · Orders will be sent to all enabled child broker accounts in this group. Real funds may be used.'
              : 'LIVE TRADING · This order will be sent only to the selected child broker account. Real funds may be used. Verify account, symbol, quantity and order type before confirming.', style: const TextStyle(fontSize: 11)),
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _quantity, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Quantity', helperText: _instrumentLoading ? 'Loading contract details…' : !_instrumentFound ? 'Instrument contract details unavailable. Refresh scrip master before trading.' : 'Lot size: $_lotSize  ·  Valid quantities: $_lotSize, ${_lotSize * 2}, ${_lotSize * 3}'),
            validator: (v) { final n = int.tryParse(v?.trim() ?? ''); if (n == null || n <= 0) return 'Enter a positive whole quantity'; if (n % _lotSize != 0) return 'Quantity must be in multiples of $_lotSize'; return null; }),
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
            items: const [DropdownMenuItem(value: 'INTRADAY', child: Text('Intraday')), DropdownMenuItem(value: 'DELIVERY', child: Text('Delivery')), DropdownMenuItem(value: 'CARRYFORWARD', child: Text('Carry forward'))],
            onChanged: _loading ? null : (v) => setState(() => _productType = v ?? 'INTRADAY'),
          ),
          if (_resultText != null) ...[
            const SizedBox(height: 16),
            Builder(builder: (context) {
              final text = _resultText!.toUpperCase();
              final failed = text.contains('FAILED') || text.contains('ERROR') || text.contains('REJECTED');
              final confirmed = text.contains('BROKER CONFIRMED');
              final acknowledged = text.contains('BROKER ACKNOWLEDGED');
              final tone = failed
                  ? const Color(0xFFB42332)
                  : confirmed
                      ? const Color(0xFF087A4B)
                      : acknowledged
                          ? const Color(0xFF176B45)
                          : const Color(0xFF9A5B00);
              final background = failed
                  ? const Color(0xFFFFEEEE)
                  : confirmed || acknowledged
                      ? const Color(0xFFE9F8F0)
                      : const Color(0xFFFFF5E5);
              final heading = failed
                  ? 'ORDER FAILED'
                  : confirmed
                      ? 'BROKER CONFIRMED'
                      : acknowledged
                          ? 'BROKER ACKNOWLEDGED'
                          : 'BROKER RESPONSE';
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tone.withOpacity(.35), width: 1.2),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(failed ? Icons.error_outline_rounded : confirmed || acknowledged ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded, color: tone, size: 20),
                    const SizedBox(width: 9),
                    Expanded(child: Text(heading, style: TextStyle(color: tone, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: .8))),
                  ]),
                  const SizedBox(height: 12),
                  SelectableText(_resultText!, style: const TextStyle(color: Color(0xFF20252D), fontSize: 12, height: 1.65, fontWeight: FontWeight.w500)),
                ]),
              );
            }),
          ],
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _loading ? null : () => Navigator.pop(context), child: Text(_resultText == null ? 'Close' : 'Done'))),
            const SizedBox(width: 14),
            Expanded(child: ElevatedButton(
              onPressed: _loading || _instrumentLoading || !_instrumentFound ? null : _placeLiveOrder,
              style: ElevatedButton.styleFrom(backgroundColor: buy ? const Color(0xFF168653) : const Color(0xFFC43D4B)),
              child: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(_instrumentLoading ? 'Loading contract…' : !_instrumentFound ? 'Contract unavailable' : _resultText == null ? 'Place LIVE ${widget.side.toUpperCase()}' : 'Submit another order'),
            )),
          ]),
        ])),
      )),
    ));
  }
}
