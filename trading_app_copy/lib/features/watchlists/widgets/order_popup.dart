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
    final theme = Theme.of(context);
    final buy = widget.side.toUpperCase() == 'BUY';
    final accent = buy ? const Color(0xFF168653) : const Color(0xFFC43D4B);
    final muted = theme.colorScheme.onSurface.withOpacity(.65);
    InputDecoration decoration(String label, {String? helper}) => InputDecoration(
      labelText: label,
      helperText: helper,
      filled: true,
      fillColor: theme.colorScheme.surfaceContainerHighest.withOpacity(.30),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: theme.dividerColor.withOpacity(.55)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accent, width: 1.6),
      ),
    );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 22, 18, 14),
            child: Row(children: [
              Container(
                width: 46, height: 46,
                decoration: BoxDecoration(
                  color: accent.withOpacity(.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.bolt_rounded, color: accent, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Place live order', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('Review every detail before sending to your broker', style: TextStyle(color: muted, fontSize: 11)),
              ])),
              IconButton(
                tooltip: 'Close order ticket',
                onPressed: _loading ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
          ),
          Divider(height: 1, color: theme.dividerColor.withOpacity(.5)),
          if (_resultText != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
              child: Builder(builder: (context) {
                final result = _resultText!.toUpperCase();
                final failed = result.contains('FAILED') || result.contains('ERROR') || result.contains('REJECTED');
                final confirmed = result.contains('BROKER CONFIRMED');
                final acknowledged = result.contains('BROKER ACKNOWLEDGED');
                final tone = failed ? const Color(0xFFB42332)
                  : confirmed || acknowledged ? const Color(0xFF087A4B) : const Color(0xFF9A5B00);
                final background = failed ? const Color(0xFFFFEEEE)
                  : confirmed || acknowledged ? const Color(0xFFE9F8F0) : const Color(0xFFFFF5E5);
                final heading = failed ? 'ORDER FAILED' : confirmed ? 'BROKER CONFIRMED'
                  : acknowledged ? 'BROKER ACKNOWLEDGED' : 'BROKER RESPONSE';
                final detail = _resultText!.split('\n').skip(1).take(2).join(' · ');
                return Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 104),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: tone.withOpacity(.35))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(failed ? Icons.error_rounded : Icons.info_rounded, color: tone, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(heading, style: TextStyle(color: tone, fontWeight: FontWeight.w900, letterSpacing: .6, fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(detail.isEmpty ? _resultText! : detail,
                        maxLines: 3, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xFF20252D), fontSize: 11, height: 1.35)),
                    ])),
                    IconButton(
                      tooltip: 'View full broker response',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: Text(heading),
                          content: SizedBox(width: 520, child: SingleChildScrollView(
                            child: SelectableText(_resultText!, style: const TextStyle(fontSize: 12, height: 1.5)),
                          )),
                          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
                        ),
                      ),
                      icon: const Icon(Icons.open_in_full_rounded, size: 18),
                    ),
                  ]),
                );
              }),
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(26, 20, 26, 20),
              child: Form(
                key: _formKey,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withOpacity(.34),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: theme.dividerColor.withOpacity(.45)),
                    ),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(widget.symbol, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: .2)),
                        const SizedBox(height: 5),
                        Text('${widget.exchange}  ·  ${_instrumentName ?? 'Market instrument'}',
                          style: TextStyle(color: muted, fontSize: 12)),
                        const SizedBox(height: 7),
                        Text('COMMUNITY  ·  ${widget.groupId}',
                          style: TextStyle(color: muted, fontSize: 10, letterSpacing: .5)),
                      ])),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(color: accent.withOpacity(.13), borderRadius: BorderRadius.circular(12)),
                        child: Text(widget.side.toUpperCase(),
                          style: TextStyle(color: accent, fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: .8)),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 22),
                  Text('1. EXECUTION TARGET', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1, color: muted)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    value: _selectedBrokerAccountId,
                    isExpanded: true,
                    decoration: decoration('Broker account', helper: 'Choose all enabled child accounts or one specific account'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('All enabled child accounts')),
                      ...widget.childAccounts.map((account) => DropdownMenuItem<String?>(
                        value: account['id']?.toString(),
                        child: Text(
                          '${account['accountName'] ?? account['clientId'] ?? 'Child account'} · ${account['broker'] is Map ? account['broker']['displayName'] ?? account['broker']['name'] ?? '' : ''}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      )),
                    ],
                    onChanged: _loading ? null : (value) => setState(() => _selectedBrokerAccountId = value),
                  ),
                  const SizedBox(height: 22),
                  Text('2. ORDER DETAILS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1, color: muted)),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _quantity,
                    keyboardType: TextInputType.number,
                    decoration: decoration('Quantity', helper: _instrumentLoading
                      ? 'Loading contract details…'
                      : !_instrumentFound
                        ? 'Contract details unavailable — refresh scrip master before trading'
                        : 'Lot size: $_lotSize  ·  Valid quantities: $_lotSize, ${_lotSize * 2}, ${_lotSize * 3}'),
                    validator: (value) {
                      final quantity = int.tryParse(value?.trim() ?? '');
                      if (quantity == null || quantity <= 0) return 'Enter a positive whole quantity';
                      if (quantity % _lotSize != 0) return 'Quantity must be in multiples of $_lotSize';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: _orderType,
                    isExpanded: true,
                    decoration: decoration('Order type'),
                    items: const [
                      DropdownMenuItem(value: 'MARKET', child: Text('Market — execute at available market price')),
                      DropdownMenuItem(value: 'LIMIT', child: Text('Limit — use your specified price')),
                    ],
                    onChanged: _loading ? null : (value) => setState(() => _orderType = value ?? 'MARKET'),
                  ),
                  if (_orderType == 'LIMIT') ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: decoration('Limit price'),
                      validator: (value) {
                        final price = double.tryParse(value?.trim() ?? '');
                        return price == null || price <= 0 ? 'Enter a positive limit price' : null;
                      },
                    ),
                  ],
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: _productType,
                    isExpanded: true,
                    decoration: decoration('Product type'),
                    items: const [
                      DropdownMenuItem(value: 'INTRADAY', child: Text('Intraday')),
                      DropdownMenuItem(value: 'DELIVERY', child: Text('Delivery')),
                      DropdownMenuItem(value: 'CARRYFORWARD', child: Text('Carry forward')),
                    ],
                    onChanged: _loading ? null : (value) => setState(() => _productType = value ?? 'INTRADAY'),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4E5),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: const Color(0xFFE4A23B).withOpacity(.45)),
                    ),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.warning_amber_rounded, color: Color(0xFF9A5B00), size: 21),
                      const SizedBox(width: 11),
                      Expanded(child: Text(
                        _selectedBrokerAccountId == null
                          ? 'LIVE ORDER: This order will be sent to ALL enabled child accounts in this group. Real funds may be used.'
                          : 'LIVE ORDER: This order will be sent ONLY to the selected child account. Real funds may be used. Verify the account, symbol and quantity.',
                        style: const TextStyle(color: Color(0xFF68420B), fontSize: 12, height: 1.55, fontWeight: FontWeight.w600),
                      )),
                    ]),
                  ),

                ]),
              ),
            ),
          ),
          Divider(height: 1, color: theme.dividerColor.withOpacity(.5)),
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 16, 26, 20),
            child: Row(children: [
              Expanded(child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _loading ? null : () => Navigator.pop(context),
                child: Text(_resultText == null ? 'Cancel' : 'Close'),
              )),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: accent.withOpacity(.45),
                  disabledForegroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _loading || _instrumentLoading || !_instrumentFound ? null : _placeLiveOrder,
                child: _loading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_instrumentLoading ? 'Loading contract…' : !_instrumentFound ? 'Contract unavailable' : _resultText == null ? 'PLACE LIVE ${widget.side.toUpperCase()}' : 'SUBMIT ANOTHER ORDER',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: .4)),
              )),
            ]),
          ),
        ]),
      ),
    );
  }
}
