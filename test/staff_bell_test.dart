import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsales_native/core/api_client.dart';
import 'package:nsales_native/core/auth_store.dart';
import 'package:nsales_native/core/staff_lookups.dart';
import 'package:nsales_native/screens/customer_notifications_screen.dart';
import 'package:provider/provider.dart';

/// Opens the bell as [user] against a stand-in server; returns the request log.
Future<List<RequestOptions>> pumpBell(WidgetTester tester, Map<String, dynamic> user) async {
  final requests = <RequestOptions>[];
  const storage = FlutterSecureStorage();
  final api = ApiClient(storage)..setSessionToken('t');
  api.dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    requests.add(options);
    final Object data = switch (options.path) {
      '/customer/notifications' => {
          'data': [
            {'id': 1, 'title': 'Stock is low', 'message': 'Cement is running out', 'is_read': false},
          ],
        },
      '/notifications/inbox' => {
          'counts': {'system': 1, 'orders': 1, 'chats': 2, 'total': 4},
          'orders': [
            {'id': 7, 'order_number': 'ORD-7', 'customer_name': 'Jane Akello', 'status': 'pending', 'status_label': 'Pending', 'total_amount': 25000, 'notification_version': 3},
          ],
          'chats': [
            {'conversation_id': 4, 'name': 'Peter Okello', 'message': 'Is it in stock?', 'unread': 2},
          ],
        },
      _ => <String, dynamic>{'data': <String, dynamic>{}},
    };
    handler.resolve(Response(requestOptions: options, statusCode: 200, data: data));
  }));
  final auth = AuthStore(api, storage)
    ..user = user
    ..authenticated = true
    ..loading = false;

  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<AuthStore>.value(value: auth),
      ChangeNotifierProvider<StaffLookups>(create: (_) => StaffLookups(api)),
    ],
    child: const MaterialApp(home: CustomerNotificationsScreen()),
  ));
  await tester.pumpAndSettle();
  return requests;
}

void main() {
  testWidgets('staff see pending orders and customer chats above system notifications', (tester) async {
    await pumpBell(tester, {'name': 'Admin', 'role': 'admin', 'permissions': ['*']});

    expect(find.text('PENDING ORDERS (1)'), findsOneWidget);
    expect(find.text('ORD-7'), findsOneWidget);
    expect(find.textContaining('Jane Akello'), findsOneWidget);
    expect(find.text('CUSTOMER CHATS (1)'), findsOneWidget);
    expect(find.text('Peter Okello'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('SYSTEM'), findsOneWidget);
    expect(find.text('Stock is low'), findsOneWidget);
  });

  testWidgets('tapping a pending order marks it read with its version', (tester) async {
    final requests = await pumpBell(tester, {'name': 'Admin', 'role': 'admin', 'permissions': ['*']});

    await tester.tap(find.text('ORD-7'));
    await tester.pumpAndSettle();

    final read = requests.where((r) => r.path == '/notifications/orders/7/read').toList();
    expect(read, hasLength(1));
    expect(read.single.data, {'notification_version': 3});
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 35));
  });

  testWidgets('customers keep the plain list and never ask for the staff inbox', (tester) async {
    final requests = await pumpBell(tester, {'name': 'Buyer', 'role': 'customer'});

    expect(find.text('Stock is low'), findsOneWidget);
    expect(find.text('ORD-7'), findsNothing);
    expect(find.text('SYSTEM'), findsNothing);
    expect(requests.any((r) => r.path == '/notifications/inbox'), isFalse);
  });
}
