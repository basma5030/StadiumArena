import 'package:material_ui/material_ui.dart';

class CustomerNotificationDetailsScreen extends StatelessWidget {
  const CustomerNotificationDetailsScreen({
    super.key,
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification details')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.notifications_active_outlined, size: 42),
            const SizedBox(height: 20),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Text(body, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 20),
            const Text(
              'This update may mean that the show or time slot is no longer '
              'available. Your existing booking record remains in your account.',
            ),
          ],
        ),
      ),
    );
  }
}
