
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

//using stateful widgets for dynamic updates
class ShowDetailsScreen extends StatefulWidget {
  final String showId;
  final ShowService? showService;

  //seat grid to be implemented
  final void Function(ShowModel show, SlotModel slot)?
  onSlotSelected;

  const ShowDetailsScreen({
    super.key,
    required this.showId,
    this.showService,
    this.onSlotSelected,
  });

  @override
  State<ShowDetailsScreen> createState() =>
      _ShowDetailsScreenState();
}

class _ShowDetailsScreenState extends State<ShowDetailsScreen> {
  late final ShowService _service;

  late Future<ShowModel?> _showFuture;
  late final Stream<List<SlotModel>> _slotsStream;

  @override
  void initState() {
    super.initState();
    _service = widget.showService ?? ShowService();

    // Fetch show once and cache the Future and slots stream
    _showFuture = _service.getShow(widget.showId);
    _slotsStream = _service.watchSlots(widget.showId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Show Details'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<ShowModel?>(
        future: _showFuture,
        builder: (context, snapshot) {
          // Loading show details
          if (snapshot.connectionState ==
              ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          // Error state
          if (snapshot.hasError) {
            return const Center(
              child: Text('Failed to load show details'),
            );
          }

          final show = snapshot.data;

          //no show found
          if (show == null) {
            return const Center(
              child: Text('Show not found'),
            );
          }

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Show banner
                show.imageUrl.trim().isEmpty
                    ? const SizedBox(
                        height: 250,
                        child: Center(
                          child: Icon(
                            Icons.image_not_supported,
                            size: 50,
                          ),
                        ),
                      )
                    : Image.network(
                        show.imageUrl,
                        height: 250,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(
                          height: 250,
                          child: Center(
                            child: Icon(
                              Icons.image_not_supported,
                              size: 50,
                            ),
                          ),
                        ),
                      ),

                // Show information
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.start,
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
                        'Show Date: ${show.showDate.toLocal().toString().split(' ')[0]}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w500,
                        ),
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

                      // Real-time slots from stream
                      StreamBuilder<List<SlotModel>>(
                        stream: _slotsStream,
                        builder: (context, slotSnapshot) {
                          // Loading slots
                          if (slotSnapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          // Error; failed to load time slots
                          if (slotSnapshot.hasError) {
                            return const Text(
                              'Failed to load time slots',
                            );
                          }

                          final slots =
                              slotSnapshot.data ?? [];

                          // Empty / no time slots
                          if (slots.isEmpty) {
                            return const Text(
                              'No time slots available',
                            );
                          }

                          // Slots list
                          return ListView.builder(
                            shrinkWrap: true,
                            physics:
                            const NeverScrollableScrollPhysics(),
                            itemCount: slots.length,
                            itemBuilder: (context, index) {
                              final slot = slots[index];

                              final availableSeats =
                                  slot.availableSeats;

                              final isCancelled =
                                  slot.status.toLowerCase() ==
                                      'cancelled';

                              final isFull =
                                  slot.status.toLowerCase() ==
                                      'full' ||
                                      availableSeats <= 0;

                              final isAvailable =
                                  !isCancelled && !isFull;

                              final statusText = isCancelled
                                  ? 'Cancelled'
                                  : isFull
                                  ? 'Full'
                                  : 'Available';

                              final statusColor = isCancelled
                                  ? Colors.red
                                  : isFull
                                  ? Colors.orange
                                  : Colors.green;

                              // Return the widget
                              return Card(
                                margin: const EdgeInsets.only(
                                  bottom: 12,
                                ),
                                child: ListTile(
                                  title: Text(slot.label),

                                  subtitle: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(height: 6),

                                      Text(
                                        'Start: ${slot.startAt.toLocal().toString().split(' ')[0]} '
                                            '${slot.startAt.toLocal().toString().split(' ')[1].substring(0, 5)}',
                                      ),

                                      Text(
                                        'Available Seats: $availableSeats',
                                      ),

                                      const SizedBox(height: 6),

                                      Chip(
                                        label: Text(statusText),
                                        backgroundColor: statusColor
                                            .withValues(alpha: 0.15),
                                        labelStyle: TextStyle(
                                          color: statusColor,
                                        ),
                                      ),
                                    ],
                                  ),

                                  trailing: isAvailable
                                      ? const Icon(
                                    Icons.arrow_forward_ios,
                                  )
                                      : null,

                                  enabled: isAvailable,

                                  onTap: isAvailable
                                      ? () {
                                    widget.onSlotSelected
                                        ?.call(show, slot);
                                  }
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
