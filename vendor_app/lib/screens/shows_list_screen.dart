import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../notifications/vendor_notification_service.dart';
import '../state/shows_controller.dart';
import '../utils/ui_helpers.dart';
import '../widgets/show_image.dart';
import '../widgets/state_views.dart';
import 'show_details_screen.dart';
import 'show_form_screen.dart';
import 'vendor_notifications_screen.dart';

/// Home of the vendor app (no login): the list of current shows.
class ShowsListScreen extends StatelessWidget {
  const ShowsListScreen({super.key});

  Future<void> _addShow(BuildContext context) async {
    final showId = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ShowFormScreen()),
    );
    if (showId == null || !context.mounted) return;

    // Go straight to the new show so the vendor can add its slots.
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ShowDetailsScreen(showId: showId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ShowsController>();
    final notifications = context.watch<VendorNotificationService>();

    final Widget body;
    switch (controller.status) {
      case LoadStatus.loading:
        body = const LoadingView();
      case LoadStatus.error:
        body = ErrorView(
          message: 'Could not load shows.\n${friendlyError(controller.error!)}',
          onRetry: controller.retry,
        );
      case LoadStatus.ready:
        body = controller.shows.isEmpty
            ? const EmptyView(
                icon: Icons.stadium_outlined,
                message: 'No shows yet.\nTap "Add show" to create one.',
              )
            : _ShowsList(shows: controller.shows);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('My shows'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const VendorNotificationsScreen(),
              ),
            ),
            icon: Badge(
              isLabelVisible: notifications.unreadCount > 0,
              label: Text('${notifications.unreadCount}'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addShow(context),
        icon: const Icon(Icons.add),
        label: const Text('Add show'),
      ),
    );
  }
}

class _ShowsList extends StatelessWidget {
  const _ShowsList({required this.shows});

  final List<ShowModel> shows;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      itemCount: shows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final show = shows[index];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.all(8),
            leading: ShowImage(
              imageBase64: show.imageBase64,
              width: 64,
              height: 64,
              borderRadius: BorderRadius.circular(8),
            ),
            title: Text(show.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '${formatDate(context, show.showDate)}  ·  '
              '${show.slotCount}/${StadiumLimits.maxSlotsPerShow} slots',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ShowDetailsScreen(showId: show.id),
              ),
            ),
          ),
        );
      },
    );
  }
}
