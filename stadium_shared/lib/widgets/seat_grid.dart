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
    this.ownBookedSeats = const {},
    this.onSeatTap,
    this.readOnly = false,
    this.enabled = true,
    this.seatsPerRow = 8,
  });

  final Iterable<int> bookedSeats;
  final Set<int> selectedSeats;
  /// Seats already confirmed by the currently signed-in customer.
  final Set<int> ownBookedSeats;
  final ValueChanged<int>? onSeatTap;

  /// Vendor view: shows seats only, no selection.
  final bool readOnly;

  /// False while a booking is being submitted or the slot is not bookable.
  final bool enabled;
  final int seatsPerRow;

  static const Color availableColor = Colors.white;
  static const Color bookedColor = Color(0xFFBDBDBD);
  static const Color selectedColor = Color(0xFFF3E7EB);
  static const Color ownBookedColor = Color(0xFF2E7D32);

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
        mainAxisExtent: 46,
      ),
      itemCount: seatCount,
      itemBuilder: (context, index) {
        final seat = StadiumLimits.minSeatNumber + index;
        final isBooked = booked.contains(seat);

        return _SeatTile(
          number: seat,
          isBooked: isBooked,
          isOwnBooked: isBooked && ownBookedSeats.contains(seat),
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
    required this.isOwnBooked,
    required this.isSelected,
    required this.onTap,
  });

  final int number;
  final bool isBooked;
  final bool isOwnBooked;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color chairColor;
    final Color numberColor;
    if (isOwnBooked) {
      fill = SeatGrid.ownBookedColor;
      chairColor = const Color(0xFF1B5E20);
      numberColor = Colors.white;
    } else if (isBooked) {
      fill = SeatGrid.bookedColor;
      chairColor = const Color(0xFF616161);
      numberColor = Colors.black87;
    } else if (isSelected) {
      fill = SeatGrid.selectedColor;
      chairColor = const Color(0xFF842B48);
      numberColor = const Color(0xFF5A142B);
    } else {
      fill = SeatGrid.availableColor;
      chairColor = const Color(0xFF455A64);
      numberColor = const Color(0xFF263238);
    }

    final state = isOwnBooked ? 'booked by you' : (isBooked ? 'unavailable' : (isSelected ? 'selected' : 'available'));

    return Semantics(
      label: 'Seat $number, $state',
      button: onTap != null,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          key: ValueKey('seat-$number'),
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: Colors.black26),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.event_seat,
                  size: 32,
                  color: chairColor,
                ),
                Positioned(
                  top: 14,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.92)
                          : Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '$number',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? chairColor : numberColor,
                      ),
                    ),
                  ),
                ),
              ],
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
        item(SeatGrid.ownBookedColor, 'Your booking'),
      ],
    );
  }
}
