import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_provider.dart';

class RiskDisclaimerPage extends ConsumerStatefulWidget {
  const RiskDisclaimerPage({super.key});

  @override
  ConsumerState<RiskDisclaimerPage> createState() => _RiskDisclaimerPageState();
}

class _RiskDisclaimerPageState extends ConsumerState<RiskDisclaimerPage> {
  bool _accepted = false;
  bool _busy = false;

  Future<void> _continue() async {
    if (!_accepted || _busy) return;
    setState(() => _busy = true);
    final saved = await ref.read(authProvider.notifier).recordRiskDisclaimerAcceptance();
    if (!mounted) return;
    if (saved) {
      context.go('/app');
    } else {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('We could not save your agreement. Please check your connection and try again.')),
      );
    }
  }

  Future<void> _retryStatus() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await ref.read(authProvider.notifier).refreshRiskDisclaimerStatus();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && ref.read(authProvider).hasAcceptedRiskDisclaimer) context.go('/app');
  }

  Future<void> _decline() async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref.read(authProvider.notifier).logout();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final auth = ref.watch(authProvider);
    if (!auth.riskDisclaimerStatusLoaded) {
      return Scaffold(
        appBar: AppBar(automaticallyImplyLeading: false, title: const Text('Checking saved agreement')),
        body: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.verified_user_outlined, size: 42),
            const SizedBox(height: 16),
            Text('We could not verify your saved agreement', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(auth.error ?? 'Connect to NexTrade and retry. We will not assume that an agreement has or has not been accepted.', textAlign: TextAlign.center),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _retryStatus, child: Text(_busy ? 'Checking…' : 'Retry status check')),
            ),
            TextButton(onPressed: _busy ? null : _decline, child: const Text('Sign out')),
          ])),
        )),
      );
    }
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Important Trading Risk Disclosure'),
        centerTitle: false,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: cs.errorContainer.withValues(alpha: .45),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(Icons.warning_amber_rounded, color: cs.error, size: 30),
                  ),
                  const SizedBox(height: 12),
                  Text('Please read before entering NexTrade',
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                    textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text('This acknowledgement is required once for your account and this disclosure version.',
                    style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Card(
                      child: Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(18),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _RiskSection(title: '1. Trading and investment risk', body: 'Trading in equities, derivatives, commodities and other financial instruments involves substantial risk. You may lose part or all of your invested capital. Past performance, displayed analytics, signals or examples do not guarantee future results. Trade only after understanding the product and your financial risk.'),
                              _RiskSection(title: '2. No investment advice or guaranteed returns', body: 'NexTrade is a technology and order-workflow platform. Unless expressly agreed in a separate written arrangement, it does not provide investment advice, portfolio management, recommendations or guaranteed profits. You make and remain responsible for every trading decision, strategy, quantity and order instruction.'),
                              _RiskSection(title: '3. Execution, slippage and market conditions', body: 'Orders may be delayed, partially filled, rejected, cancelled or executed at a price different from the displayed price. Slippage, gaps, volatility, liquidity, circuit limits, exchange rules, broker risk controls and network latency may affect execution. A displayed LTP, chart, quote or market-depth snapshot is informational and may be delayed or unavailable; it is not an execution-price guarantee.'),
                              _RiskSection(title: '4. Broker, exchange and technology interruptions', body: 'Order routing and market data depend on third-party brokers, exchanges, internet connectivity, cloud infrastructure and external APIs. Outages, maintenance, API limits, authentication expiry, incorrect or stale data and other failures may prevent or delay actions. Always verify order status and positions with your broker. Do not assume an order succeeded solely because the app displayed a request or acknowledgement.'),
                              _RiskSection(title: '5. User responsibility and safeguards', body: 'You are responsible for protecting your credentials and API keys, configuring account permissions and risk limits, checking symbols, quantities, product types and prices, monitoring open positions, and maintaining appropriate backup access with your broker. Test strategies carefully and use available risk controls. Never share credentials or leave unattended automated strategies running.'),
                              _RiskSection(title: '6. Platform limitation and liability', body: 'To the extent permitted by applicable law and the governing customer agreement, NexTrade and its operator are not responsible for trading losses, opportunity losses, missed trades, slippage, broker or exchange actions, connectivity failures, data interruptions or indirect losses arising from use of the platform. Nothing in this notice excludes liability that cannot legally be excluded or limits any non-waivable consumer or statutory rights.'),
                              _RiskSection(title: '7. Fees, subscriptions and refunds', body: 'Subscription and service fees are generally non-refundable once the applicable service period or digital service has commenced, except where a refund is required by applicable law or expressly approved under the published refund policy. Review the plan, billing period, included features and renewal terms before purchase. Trading losses, slippage or dissatisfaction with trading outcomes are not grounds for a subscription refund.'),
                              _RiskSection(title: '8. Your acknowledgement', body: 'By selecting “I Agree & Continue”, you confirm that you have read and understood this risk disclosure, accept the risks of using trading technology and will independently verify orders and account information with your broker. This acknowledgement does not replace any broker, exchange, regulatory or statutory agreement that may apply.'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: _accepted,
                    onChanged: (value) => setState(() => _accepted = value == true),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('I have read, understood and agree to the Risk Disclosure and Platform Terms above.'),
                    subtitle: const Text('You must tick this box to continue. If you do not agree, sign out.'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: OutlinedButton(
                        onPressed: _busy ? null : _decline,
                        child: const Text('I Do Not Agree — Sign Out'),
                      )),
                      const SizedBox(width: 12),
                      Expanded(child: FilledButton(
                        onPressed: _accepted && !_busy ? _continue : null,
                        child: const Text('I Agree & Continue'),
                      )),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RiskSection extends StatelessWidget {
  final String title;
  final String body;
  const _RiskSection({required this.title, required this.body});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
      const SizedBox(height: 5),
      Text(body, style: const TextStyle(fontSize: 12, height: 1.55)),
    ]),
  );
}
