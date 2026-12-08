
import 'package:flutter/material.dart';
// import '../services/notification_service.dart';

class UnreadNotificationBadge extends StatelessWidget {
  final VoidCallback onTap;

  const UnreadNotificationBadge({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
   // final service = MockNotificationService.instance;

    return AnimatedBuilder(
      animation: service,
      builder: (context, child) {
        final count = service.unreadCount;

        return IconButton(
            onPressed: onTap,
            tooltip: 'Notifications',
            icon: Stack(
                clipBehavior: Clip.none,
                children: [
                const Icon(Icons.notifications_outlined),
            if (count > 0)
        Positioned(
          right: -6,
          top: -6,
          child: Container(
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(
              minWidth: 18,
              minHeight: 18,
            ),
            decoration: const BoxDecoration(
              color: Colors.red,
              shape: BoxShape.circle,
            ),
            child: Text(
              count > 99 ? '99+' : '$count',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ],
        ),
        );
      },
    );
  }
}
