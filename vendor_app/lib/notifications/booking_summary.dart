import 'package:stadium_shared/stadium_shared.dart';

/// Text of the "Bookings summary" notification shown when the vendor opens
/// the app.
class BookingSummary {
  const BookingSummary({
    required this.title,
    required this.body,
    required this.lines,
  });

  final String title;

  /// One-line text (collapsed notification).
  final String body;

  /// One line per slot that has bookings (expanded notification).
  final List<String> lines;

  /// Builds the summary from active shows and their slots.
  static BookingSummary fromData(
    List<ShowModel> shows,
    Map<String, List<SlotModel>> slotsByShow,
  ) {
    var totalSeats = 0;
    var bookedSlots = 0;
    final lines = <String>[];

    for (final show in shows) {
      for (final slot in slotsByShow[show.id] ?? const <SlotModel>[]) {
        if (slot.totalBooked <= 0) continue;
        totalSeats += slot.totalBooked;
        bookedSlots++;
        lines.add(
          '${show.title} · ${slot.label}: '
          '${slot.totalBooked}/${slot.totalSeats} booked',
        );
      }
    }

    if (totalSeats == 0) {
      return BookingSummary(
        title: 'Bookings summary',
        body: shows.isEmpty
            ? 'You have no active shows yet.'
            : 'No seats booked yet in your ${shows.length} '
                  'show${shows.length == 1 ? '' : 's'}.',
        lines: const [],
      );
    }

    return BookingSummary(
      title: 'Bookings summary',
      body:
          '$totalSeats seat${totalSeats == 1 ? '' : 's'} booked in '
          '$bookedSlots slot${bookedSlots == 1 ? '' : 's'}.',
      lines: lines,
    );
  }

  /// Reads the current data once from Firestore and builds the summary.
  static Future<BookingSummary> load(ShowService service) async {
    final shows = await service.watchActiveShows().first;
    final slotsByShow = <String, List<SlotModel>>{};
    for (final show in shows) {
      slotsByShow[show.id] = await service.watchSlots(show.id).first;
    }
    return fromData(shows, slotsByShow);
  }
}
