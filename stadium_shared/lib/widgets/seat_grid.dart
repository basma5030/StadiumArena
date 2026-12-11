import 'package:material_ui/material_ui.dart';

import '../firestore_constants.dart';

/// The 47-seat grid shared by both apps.
///
/// Contract (CONTRACTS.md): `bookedSeats`, `selectedSeats`, `onSeatTap`,
/// `readOnly`. The widget never talks to Firestore itself.
///
/// Colors: white = available, grey = booked, green = selected by this user.
class SeatGrid extends StatelessWidget {
  const SeatGrid({
    super.key,
    required this.bookedSeats,
    this.selectedSeats = const {},
    this.onSeatTap,
    this.readOnly = false,
    this.enabled = true,
    this.seatsPerRow = 8,
  });

  final Iterable<int> bookedSeats;
  final Set<int> selectedSeats;
  final ValueChanged<int>? onSeatTap;

  /// Vendor view: shows seats only, no selection.
  final bool readOnly;

  /// False while a booking is being submitted or the slot is not bookable.
  final bool enabled;
  final int seatsPerRow;

  static const Color availableColor = Colors.white;
  static const Color bookedColor = Color(0xFFBDBDBD);
  static const Color selectedColor = Color(0xFF43A047);

  @override
  Widget build(BuildContext context) {
    final booked = bookedSeats.toSet();
    final seatCount =
        StadiumLimits.maxSeatNumber - StadiumLimits.minSeatNumber + 1;

    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: seatsPerRow,
        // Keep the existing seat-row height while allowing each column
        // to adapt to the available screen width.
        mainAxisExtent: 46,
      ),
      itemCount: seatCount,
      itemBuilder: (context, index) {
        final seat = StadiumLimits.minSeatNumber + index;
        final isBooked = booked.contains(seat);

        return _SeatTile(
          number: seat,
          isBooked: isBooked,
          isSelected: selectedSeats.contains(seat),
          onTap:
              readOnly || !enabled || isBooked || onSeatTap == null
                  ? null
                  : () => onSeatTap!(seat),
        );
      },
    );
  }
}

class _SeatTile extends StatelessWidget {
  const _SeatTile({
    required this.number,
    required this.isBooked,
    required this.isSelected,
    required this.onTap,
  });

  final int number;
  final bool isBooked;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color text;
    if (isBooked) {
      fill = SeatGrid.bookedColor;
      text = Colors.black54;
    } else if (isSelected) {
      fill = SeatGrid.selectedColor;
      text = Colors.white;
    } else {
      fill = SeatGrid.availableColor;
      text = Colors.black87;
    }

    final state = isBooked
        ? 'booked'
        : (isSelected ? 'selected' : 'available');

    return Semantics(
      label: 'Seat $number, $state',
      button: onTap != null,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          key: ValueKey('seat-$number'),
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: const BorderSide(color: Colors.black26),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: onTap,
            child: SizedBox(
              width: double.infinity,
              height: 34,
              child: Center(
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small legend: Available / Booked / Selected.
class SeatLegend extends StatelessWidget {
  const SeatLegend({super.key, this.showSelected = true});

  final bool showSelected;

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.black26),
          ),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );

    return Wrap(
      spacing: 16,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        item(SeatGrid.availableColor, 'Available'),
        item(SeatGrid.bookedColor, 'Booked'),
        if (showSelected) item(SeatGrid.selectedColor, 'Selected'),
      ],
    );
  }
}
