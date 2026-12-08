
import 'package:flutter/material.dart';

import '../services/mock_notification_service.dart';
import '../widgets/notification_tile.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = MockNotificationService.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          AnimatedBuilder(
            animation: service,
            builder: (context, child) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                  ),
                  child: Text(
                    'Unread: ${service.unreadCount}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Mark all as read',
            icon: const Icon(Icons.done_all),
            onPressed: service.unreadCount == 0
                ? null
                : service.markAllAsRead,
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: service,
        builder: (context, child) {
          final notifications = service.notifications;

          if (notifications.isEmpty) {
            return const Center(
              child: Text('No notifications yet.'),
            );
          }

          return ListView.builder(
            itemCount: notifications.length,
            itemBuilder: (context, index) {
              final notification = notifications[index];

              return NotificationTile(
                notification: notification,
                onTap: () {
                  service.markAsRead(notification.id);

                  ScaffoldMessenger.of(context)
                      .showSnackBar(
                    SnackBar(
                      content: Text(
                        '${notification.title} marked as read',
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: PopupMenuButton<String>(
        tooltip: 'Simulate notification',
        icon: const Icon(Icons.add_alert),
        onSelected: (value) {
          if (value == 'created') {
            service.addMockBookingCreated();
          } else if (value == 'cancelled') {
            service.addMockBookingCancelled();
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(
            value: 'created',
            child: Text('Simulate booking created'),
          ),
          PopupMenuItem(
            value: 'cancelled',
            child: Text('Simulate booking cancelled'),
          ),
        ],
      ),
    );
  }
}
