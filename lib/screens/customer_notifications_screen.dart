import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/auth_store.dart';
import '../core/customer_api.dart';
import '../core/format.dart';
import '../core/user_access.dart';
import 'notification_settings_screen.dart';
import 'staff/chat_screens.dart';
import 'staff/order_screens.dart';

/// The bell. Everyone sees their system notifications; staff also see the
/// pending orders and unread customer chats the website's bell shows.
class CustomerNotificationsScreen extends StatefulWidget {
  const CustomerNotificationsScreen({super.key});

  @override
  State<CustomerNotificationsScreen> createState() =>
      _CustomerNotificationsScreenState();
}

class _CustomerNotificationsScreenState
    extends State<CustomerNotificationsScreen> {
  bool loading = true;
  List<dynamic> rows = [];
  List<dynamic> orders = [];
  List<dynamic> chats = [];

  late final CustomerApi customerApi;
  late final bool isStaff;

  @override
  void initState() {
    super.initState();
    customerApi = CustomerApi(context.read<ApiClient>());
    isStaff = !UserAccess(context.read<AuthStore>().user).isCustomer;
    load();
  }

  Future<void> load() async {
    final result = await customerApi.notifications();
    var pendingOrders = <dynamic>[];
    var pendingChats = <dynamic>[];
    if (isStaff) {
      try {
        final inbox = await customerApi.inbox();
        pendingOrders = List<dynamic>.from(inbox['orders'] ?? const []);
        pendingChats = List<dynamic>.from(inbox['chats'] ?? const []);
      } catch (_) {
        // An older server has no inbox: show system notifications only.
      }
    }
    if (!mounted) return;

    setState(() {
      rows = result;
      orders = pendingOrders;
      chats = pendingChats;
      loading = false;
    });
  }

  Future<void> openNotification(Map<String, dynamic> row) async {
    if (row['is_read'] != true) {
      await customerApi.readNotification(int.parse('${row['id']}'));
      row['is_read'] = true;
      if (mounted) setState(() {});
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${row['title'] ?? 'Notification'}'),
        content: Text('${row['message'] ?? ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> openOrder(Map<String, dynamic> order) async {
    final id = int.parse('${order['id']}');
    try {
      await customerApi.readOrderNotification(id, int.tryParse('${order['notification_version']}') ?? 1);
    } catch (_) {
      // Changed since it was listed (or offline): the reload below shows the current state.
    }
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: id)));
    if (mounted) load();
  }

  Future<void> openChat(Map<String, dynamic> chat) async {
    // Opening the conversation marks its messages read on the server.
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatThreadScreen(conversationId: int.parse('${chat['conversation_id']}'))),
    );
    if (mounted) load();
  }

  Future<void> readAll() async {
    await customerApi.readAllNotifications();
    for (final raw in rows) {
      (raw as Map)['is_read'] = true;
    }
    if (mounted) setState(() {});
  }

  Widget heading(String text, {int? count}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Text(
          count == null ? text.toUpperCase() : '${text.toUpperCase()} ($count)',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .6, color: context.muted),
        ),
      );

  Widget orderTile(Map<String, dynamic> order) => Card(
        elevation: 0,
        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .35),
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.shopping_cart_outlined)),
          title: Text('${order['order_number'] ?? 'Order'}', style: const TextStyle(fontWeight: FontWeight.w900)),
          subtitle: Text(
            [order['customer_name'], order['status_label'] ?? order['status'], if (order['total_amount'] != null) money(order['total_amount'])]
                .where((part) => part != null && '$part'.isNotEmpty)
                .join(' | '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openOrder(order),
        ),
      );

  Widget chatTile(Map<String, dynamic> chat) {
    final unread = int.tryParse('${chat['unread'] ?? 0}') ?? 0;
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .35),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.chat_bubble_outline)),
        title: Text('${chat['name'] ?? 'Customer'}', style: const TextStyle(fontWeight: FontWeight.w900)),
        subtitle: Text('${chat['message'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: unread > 0
            ? Badge(label: Text(unread > 99 ? '99+' : '$unread'))
            : const Icon(Icons.chevron_right),
        onTap: () => openChat(chat),
      ),
    );
  }

  Widget systemTile(Map<String, dynamic> row) {
    final unread = row['is_read'] != true;

    return Card(
      elevation: 0,
      color: unread
          ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .35)
          : null,
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(
            unread ? Icons.notifications_active_outlined : Icons.notifications_none,
          ),
        ),
        title: Text(
          '${row['title'] ?? 'Notification'}',
          style: TextStyle(fontWeight: unread ? FontWeight.w900 : FontWeight.w700),
        ),
        subtitle: Text(
          '${row['message'] ?? ''}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: unread ? const Icon(Icons.circle, size: 9, color: Colors.red) : null,
        onTap: () => openNotification(row),
      ),
    );
  }

  List<Widget> content() {
    final hasPending = orders.isNotEmpty || chats.isNotEmpty;
    if (rows.isEmpty && !hasPending) {
      return const [
        SizedBox(height: 160),
        Center(child: Text('No notifications yet.')),
      ];
    }

    return [
      if (orders.isNotEmpty) ...[
        heading('Pending orders', count: orders.length),
        for (final order in orders) orderTile(Map<String, dynamic>.from(order as Map)),
      ],
      if (chats.isNotEmpty) ...[
        heading('Customer chats', count: chats.length),
        for (final chat in chats) chatTile(Map<String, dynamic>.from(chat as Map)),
      ],
      if (hasPending && rows.isNotEmpty) heading('System'),
      for (final raw in rows) systemTile(Map<String, dynamic>.from(raw as Map)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: rows.any((e) => (e as Map)['is_read'] != true)
                ? readAll
                : null,
            // White on the brand-coloured top bar.
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white54,
            ),
            child: const Text('Read all'),
          ),
          IconButton(
            tooltip: 'Notification settings',
            icon: const Icon(Icons.tune),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()));
              // Muted types disappear from the list.
              load();
            },
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: content(),
              ),
            ),
    );
  }
}
