import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../widgets/show_image.dart';

class ShowDetailsScreen extends StatefulWidget {
  const ShowDetailsScreen({
    super.key,
    required this.showId,
    this.showService,
    this.onSlotSelected,
  });

  final String showId;
  final ShowService? showService;
  final void Function(ShowModel show, SlotModel slot)? onSlotSelected;

  @override
  State<ShowDetailsScreen> createState() => _ShowDetailsScreenState();
}

class _ShowDetailsScreenState extends State<ShowDetailsScreen> {
  late ShowService _service;
  late Future<ShowModel?> _showFuture;
  late Stream<List<SlotModel>> _slotsStream;
  Timer? _expiryRefreshTimer;

  @override
  void initState() {
    super.initState();
    _service = widget.showService ?? ShowService();
    _load();
    _expiryRefreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) { if (mounted) setState(() {}); },
    );
  }

  @override
  void dispose() {
    _expiryRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ShowDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showId != widget.showId ||
        oldWidget.showService != widget.showService) {
      _service = widget.showService ?? ShowService();
      _load();
    }
  }

  void _load() {
    _showFuture = _service.getShow(widget.showId);
    _slotsStream = _service.watchSlots(widget.showId);
  }

  String _date(DateTime value) {
    final date = value.toLocal();
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Show Details'),
        backgroundColor: Colors.white,
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: FutureBuilder<ShowModel?>(
        future: _showFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Failed to load show details.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => setState(_load),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          final show = snapshot.data;
          if (show == null) {
            return const Center(child: Text('Show not found'));
          }
          if (!ShowService.isShowCurrentOrUpcoming(show)) {
            return const Center(child: Text('This show has ended.'));
          }

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShowImage(
                  imageBase64: show.imageBase64,
                  height: 250,
                  width: double.infinity,
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        show.title,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(show.description),
                      const SizedBox(height: 12),
                      Text(
                        'Show Date: ${_date(show.showDate)}',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Available Time Slots',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      StreamBuilder<List<SlotModel>>(
                        stream: _slotsStream,
                        builder: (context, slotSnapshot) {
                          if (slotSnapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (slotSnapshot.hasError) {
                            return const Text('Failed to load time slots.');
                          }

                          final slots = (slotSnapshot.data ?? const [])
                              .where(ShowService.isSlotUpcoming)
                              .toList(growable: false);
                          if (slots.isEmpty) {
                            return const Text('No upcoming time slots available');
                          }

                          return ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: slots.length,
                            itemBuilder: (context, index) {
                              final slot = slots[index];
                              final isCancelled =
                                  slot.status == SlotStatus.cancelled;
                              final isFull =
                                  slot.status == SlotStatus.full ||
                                  slot.availableSeats <= 0;
                              final isAvailable =
                                  slot.status == SlotStatus.available &&
                                  !isFull;

                              final statusText = isCancelled
                                  ? 'Cancelled'
                                  : isFull
                                  ? 'Full'
                                  : isAvailable
                                  ? 'Available'
                                  : 'Unavailable';
                              final statusColor = isCancelled
                                  ? Colors.red
                                  : isFull
                                  ? Colors.orange
                                  : isAvailable
                                  ? Colors.green
                                  : Colors.grey;

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: ListTile(
                                  title: Text(slot.label),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(height: 6),
                                      Text(
                                        'Start: ${_date(slot.startAt)} '
                                        '${TimeOfDay.fromDateTime(slot.startAt.toLocal()).format(context)}',
                                      ),
                                      Text(
                                        'Available Seats: ${slot.availableSeats}',
                                      ),
                                      const SizedBox(height: 6),
                                      Chip(
                                        label: Text(statusText),
                                        backgroundColor:
                                            statusColor.withValues(alpha: 0.15),
                                        labelStyle: TextStyle(
                                          color: statusColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                  trailing: isAvailable
                                      ? const Icon(Icons.arrow_forward_ios)
                                      : null,
                                  enabled: isAvailable,
                                  onTap: isAvailable
                                      ? () => widget.onSlotSelected?.call(
                                          show,
                                          slot,
                                        )
                                      : null,
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
