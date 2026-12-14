import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../Cubits/notification/notification_cubit.dart';
import '../Cubits/notification/notification_state.dart';

class CustomerNotificationsScreen extends StatefulWidget {
  const CustomerNotificationsScreen({
    super.key,
    required this.userId,
    required this.onOpen,
  });

  final String userId;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  State<CustomerNotificationsScreen> createState() =>
      _CustomerNotificationsScreenState();
}

class _CustomerNotificationsScreenState
    extends State<CustomerNotificationsScreen> {
  @override
  void initState() {
    super.initState();
    context.read<NotificationCubit>().watchNotifications(widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () => context.read<NotificationCubit>().markAllRead(),
            child: const Text('Mark all read'),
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
                  Text('No saved notifications yet.'),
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
                leading: const CircleAvatar(
                  child: Icon(Icons.notifications_outlined),
                ),
                title: Text(
                  item.title,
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
                  if (mounted) {
                    widget.onOpen({
                    ...item.data,
                    'notificationId': item.id,
                  });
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
