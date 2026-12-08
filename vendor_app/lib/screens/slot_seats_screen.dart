import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

/// Live read-only seat map for one show slot.
class SlotSeatsScreen extends StatelessWidget {
  const SlotSeatsScreen({
    super.key,
    required this.showId,
    required this.showTitle,
    required this.slotId,
  });

  final String showId;
  final String showTitle;
  final String slotId;

  @override
  Widget build(BuildContext context) {
    final service = context.read<ShowService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(showTitle, overflow: TextOverflow.ellipsis),
      ),
      body: StreamBuilder<List<SlotModel>>(
        stream: service.watchSlots(showId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load seats: ${snapshot.error}'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          SlotModel? slot;
          for (final item in snapshot.data!) {
            if (item.id == slotId) {
              slot = item;
              break;
            }
          }
          if (slot == null) {
            return const Center(child: Text('This slot is no longer available.'));
          }

          final booked = slot.bookedSeats.toSet();
          final available = slot.totalSeats - booked.length;
          final colors = Theme.of(context).colorScheme;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot.label,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${slot.totalBooked}/${slot.totalSeats} seats booked · $available available',
                    ),
                    if (slot.isCancelled)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'This slot is cancelled.',
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        _SeatLegend(color: colors.primary, label: 'Available'),
                        _SeatLegend(color: colors.error, label: 'Booked'),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 1,
                  ),
                  itemCount: slot.totalSeats,
                  itemBuilder: (context, index) {
                    final seatNumber = index + 1;
                    final isBooked = booked.contains(seatNumber);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: isBooked
                            ? colors.errorContainer
                            : colors.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isBooked ? colors.error : colors.primary,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '$seatNumber',
                          style: TextStyle(
                            color: isBooked
                                ? colors.onErrorContainer
                                : colors.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SeatLegend extends StatelessWidget {
  const _SeatLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}
