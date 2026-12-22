import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsales_native/screens/customer_orders_screen.dart';
import 'package:nsales_native/screens/expenses_screen.dart';
import 'package:nsales_native/widgets/filter_bar.dart';

import 'staff_harness.dart';

void main() {
  setUp(() => filterClock = () => DateTime(2026, 11, 16, 9));
  tearDown(() => filterClock = DateTime.now);

  testWidgets('the Month Expenses card range applies and survives a search', (tester) async {
    final server = await pumpStaff(
      tester,
      Scaffold(body: const ExpensesScreen(from: '2026-11-01', to: '2026-11-15')),
      server: StaffServer((_) => page([])),
    );

    expect(server.lastQuery('/expenses'), {'q': '', 'from': '2026-11-01', 'to': '2026-11-15'});
    expect(find.text('1 Nov - 15 Nov 2026'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'rent');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(server.lastQuery('/expenses'), {'q': 'rent', 'from': '2026-11-01', 'to': '2026-11-15'});

    // Removing the range keeps the search.
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('active-filter-date')), matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(server.lastQuery('/expenses'), {'q': 'rent'});
  });

  testWidgets('a customer order card opens the list on its status', (tester) async {
    await pumpStaff(tester, const Scaffold(body: CustomerOrdersScreen(initialStatus: 'pending')));

    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pending')).selected, isTrue);
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All')).selected, isFalse);
  });
}
