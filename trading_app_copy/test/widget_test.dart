import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_app/main.dart';

void main() {
  testWidgets('TradingApp builds', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: TradingApp()));
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
