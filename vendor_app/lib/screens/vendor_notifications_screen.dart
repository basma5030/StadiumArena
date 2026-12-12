import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../Cubits/notification/notification_cubit.dart';
import '../Cubits/notification/notification_state.dart';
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
      if (mounted) context.read<NotificationCubit>().loadNotifications();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          BlocBuilder<NotificationCubit, NotificationState>(
            builder: (context, state) => state.unreadCount == 0
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: () =>
                        context.read<NotificationCubit>().markAllRead(),
                    child: const Text('Mark all read'),
                  ),
          ),
        ],
      ),
      body: BlocBuilder<NotificationCubit, NotificationState>(
        builder: (context, state) {
          if (state.status == NotificationStatus.loading &&
              state.notifications.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.status == NotificationStatus.failure &&
              state.notifications.isEmpty) {
            return Center(
              child: Text(state.errorMessage ?? 'Could not load notifications.'),
            );
          }
          if (state.notifications.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none, size: 52),
                  SizedBox(height: 12),
                  Text('No notifications yet.'),
                ],
              ),
            );
          }
          return ListView.separated(
            itemCount: state.notifications.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final item = state.notifications[index];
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
                  await context.read<NotificationCubit>().markRead(item.id);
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
          );
        },
      ),
    );
  }
}
