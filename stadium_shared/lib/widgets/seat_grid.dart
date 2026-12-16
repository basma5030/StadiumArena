import 'package:material_ui/material_ui.dart';

import '../firestore_constants.dart';

/// The 47-seat grid shared by both apps.
///
/// Rows 1–4 contain 4 seats on the left and 5 on the right, with a central
/// aisle. The final row contains 11 adjacent seats with no aisle or spacing.
/// Seat numbering and booking state are unchanged.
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

  /// Retained for source compatibility with existing callers.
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

    Widget tile(int seat, {bool flush = false}) {
      final isBooked = booked.contains(seat);
      return Expanded(
        child: _SeatTile(
          number: seat,
          isBooked: isBooked,
          isOwnBooked: isBooked && ownBookedSeats.contains(seat),
          isSelected: selectedSeats.contains(seat),
          flush: flush,
          onTap: readOnly || !enabled || isBooked || onSeatTap == null
              ? null
              : () => onSeatTap!(seat),
        ),
      );
    }

    final rows = <Widget>[];
    for (var row = 0; row < 4; row++) {
      final firstSeat = StadiumLimits.minSeatNumber + row * 9;
      rows.add(
        SizedBox(
          height: 44,
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Row(
                  children: [
                    for (var seat = firstSeat; seat < firstSeat + 4; seat++)
                      tile(seat),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 5,
                child: Row(
                  children: [
                    for (var seat = firstSeat + 4; seat < firstSeat + 9; seat++)
                      tile(seat),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      rows.add(const SizedBox(height: 8));
    }

    final lastRowStart = StadiumLimits.minSeatNumber + 36;
    rows.add(
      SizedBox(
        height: 44,
        child: Row(
          children: [
            for (var seat = lastRowStart; seat < lastRowStart + 11; seat++)
              tile(seat, flush: true),
          ],
        ),
      ),
    );

    assert(seatCount == 47);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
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
    required this.flush,
  });

  final int number;
  final bool isBooked;
  final bool isOwnBooked;
  final bool isSelected;
  final VoidCallback? onTap;
  final bool flush;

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

    final state = isOwnBooked
        ? 'booked by you'
        : (isBooked ? 'unavailable' : (isSelected ? 'selected' : 'available'));

    return Semantics(
      label: 'Seat $number, $state',
      button: onTap != null,
      child: Padding(
        padding: EdgeInsets.all(flush ? 0 : 1),
        child: Material(
          key: ValueKey('seat-$number'),
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(flush ? 2 : 6),
            side: const BorderSide(color: Colors.black26),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(flush ? 2 : 6),
            onTap: onTap,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.event_seat,
                  size: flush ? 19 : 23,
                  color: chairColor,
                ),
                Positioned(
                  bottom: 4,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 1,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      '$number',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 8,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: numberColor,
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
  const SeatLegend({
    super.key,
    this.showSelected = true,
    this.showOwnBooked = true,
  });

  final bool showSelected;
  final bool showOwnBooked;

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
        if (showOwnBooked) item(SeatGrid.ownBookedColor, 'Your booking'),
      ],
    );
  }
}
