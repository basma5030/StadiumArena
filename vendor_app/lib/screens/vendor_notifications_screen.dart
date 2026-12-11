import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../notifications/vendor_notification_service.dart';
import '../routes/app_routes.dart';

class VendorNotificationsScreen extends StatefulWidget {
  const VendorNotificationsScreen({super.key});

  @override
  State<VendorNotificationsScreen> createState() =>
      _VendorNotificationsScreenState();
}

class _VendorNotificationsScreenState extends State<VendorNotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<VendorNotificationService>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final notifications = context.watch<VendorNotificationService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (notifications.unreadCount > 0)
            TextButton(
              onPressed: notifications.markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: notifications.items.isEmpty
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none, size: 52),
                  SizedBox(height: 12),
                  Text('No notifications yet.'),
                ],
              ),
            )
          : ListView.separated(
              itemCount: notifications.items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = notifications.items[index];
                return ListTile(
                  leading: CircleAvatar(
                    child: Icon(
                      item.data['type'] == 'booking_created'
                          ? Icons.event_seat
                          : Icons.notifications,
                    ),
                  ),
                  title: Text(
                    item.title.isEmpty ? 'Stadium Arena' : item.title,
                    style: TextStyle(
                      fontWeight:
                          item.isRead ? FontWeight.normal : FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(item.body),
                  trailing: item.isRead
                      ? null
                      : const Icon(Icons.circle, size: 10, color: Colors.blue),
                  onTap: () async {
                    await notifications.markRead(item.id);
                    final showId = item.data['showId']?.toString() ?? '';
                    if (showId.isEmpty || !context.mounted) return;
                    final slotId = item.data['slotId']?.toString() ?? '';
                    if (slotId.isEmpty) {
                      Navigator.of(context).pushNamed<void>(
                        VendorRoutes.showDetails,
                        arguments: VendorShowDetailsRouteArgs(showId: showId),
                      );
                    } else {
                      Navigator.of(context).pushNamed<void>(
                        VendorRoutes.slotSeats,
                        arguments: VendorSlotSeatsRouteArgs(
                          showId: showId,
                          showTitle:
                              item.data['showTitle']?.toString() ?? 'Show seats',
                          slotId: slotId,
                        ),
                      );
                    }
                  },
                );
              },
            ),
    );
  }
}
