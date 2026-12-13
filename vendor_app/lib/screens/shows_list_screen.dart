import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../notifications/vendor_notification_service.dart';
import '../state/shows_controller.dart';
import '../utils/ui_helpers.dart';
import '../widgets/show_image.dart';
import '../widgets/state_views.dart';
import '../routes/app_routes.dart';

/// Home of the vendor app (no login): the list of current shows.
class ShowsListScreen extends StatefulWidget {
  const ShowsListScreen({super.key});
  @override
  State<ShowsListScreen> createState() => _ShowsListScreenState();
}
class _ShowsListScreenState extends State<ShowsListScreen> {
  final _search = TextEditingController();
  String _filter = 'all';
  @override
  void dispose() { _search.dispose(); super.dispose(); }
  Future<void> _addShow(BuildContext context) async {
    final showId = await Navigator.of(context).pushNamed<String>(
      VendorRoutes.showForm,
      arguments: const VendorShowFormRouteArgs(),
    );
    if (showId == null || !context.mounted) return;

    // Open the new show so the vendor can review it or add more slots.
    await Navigator.of(context).pushNamed<void>(
      VendorRoutes.showDetails,
      arguments: VendorShowDetailsRouteArgs(showId: showId),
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
            : _ShowsList(shows: controller.shows, query: _search.text, filter: _filter);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('My shows'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => Navigator.of(context).pushNamed<void>(
              VendorRoutes.notifications,
            ),
            icon: Badge(
              isLabelVisible: notifications.unreadCount > 0,
              label: Text('${notifications.unreadCount}'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(controller: _search, onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: 'Search shows by title', prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: () { _search.clear(); setState(() {}); }, icon: const Icon(Icons.clear)),
              border: const OutlineInputBorder()),
          ),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'all', label: Text('All')), ButtonSegment(value: 'open', label: Text('Open')), ButtonSegment(value: 'closed', label: Text('Closed'))],
            selected: {_filter}, onSelectionChanged: (value) => setState(() => _filter = value.first),
          ),
        ),
        Expanded(child: body),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addShow(context),
        icon: const Icon(Icons.add),
        label: const Text('Add show'),
      ),
    );
  }
}

class _ShowsList extends StatelessWidget {
  const _ShowsList({required this.shows, required this.query, required this.filter});
  final List<ShowModel> shows;
  final String query;
  final String filter;
  bool _isExpired(ShowModel show) => !ShowService.isShowCurrentOrUpcoming(show);
  bool _isOpen(ShowModel show) => show.status == ShowStatus.active && !_isExpired(show);

  @override
  Widget build(BuildContext context) {
    final filtered = shows.where((show) {
      if (!ShowService.matchesSearch(show, query)) return false;
      if (filter == 'open') return _isOpen(show);
      if (filter == 'closed') return !_isOpen(show);
      return true;
    }).toList(growable: false);
    if (filtered.isEmpty) return const Center(child: Text('No shows match this search/filter.'));
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final show = filtered[index];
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
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  label: Text(
                    _isExpired(show)
                        ? 'Expired'
                        : (_isOpen(show) ? 'Open' : 'Closed'),
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () => Navigator.of(context).pushNamed<void>(
              VendorRoutes.showDetails,
              arguments: VendorShowDetailsRouteArgs(showId: show.id),
            ),
          ),
        );
      },
    );
  }
}
