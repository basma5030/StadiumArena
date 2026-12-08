
import 'package:flutter/material.dart';
import 'package:stadium_shared/models/notification_model.dart';

class NotificationTile extends StatelessWidget {
  final NotificationModel notification;
  final VoidCallback onTap;

  const NotificationTile({
    super.key,
    required this.notification,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isCreated = notification.type == 'booking_created';

    final icon = isCreated
        ? Icons.event_available
        : Icons.event_busy;

    final color = isCreated
        ? Colors.green
        : Colors.orange;

    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(icon, color: color),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                notification.title,
                style: TextStyle(
                  fontWeight: notification.isRead
                      ? FontWeight.normal
                      : FontWeight.bold,
                ),
              ),
            ),
            if (!notification.isRead)
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: Colors.blue,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 6),
            Text(notification.body),
            const SizedBox(height: 8),
            Text(
              'Show: ${notification.showId}',
              style: const TextStyle(fontSize: 12),
            ),
            Text(
              'Slot: ${notification.slotId}',
              style: const TextStyle(fontSize: 12),
            ),
            Text(
              'Total booked: ${notification.totalBooked}',
              style: const TextStyle(fontSize: 12),
            ),
            if (notification.createdAt != null)
              Text(
                _formatDate(notification.createdAt!),
                style: const TextStyle(fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    return '${local.day}/${local.month}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
