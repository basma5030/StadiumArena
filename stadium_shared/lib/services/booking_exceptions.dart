/// Thrown when one or more requested seats were booked by someone else
/// (for example in a concurrent transaction). Nothing was written.
class SeatsTakenException implements Exception {
  /// The requested seats that are no longer available.
  final List<int> takenSeats;

  const SeatsTakenException(this.takenSeats);

  String get message => takenSeats.length == 1
      ? 'Seat ${takenSeats.first} was just booked by someone else.'
      : 'Seats ${takenSeats.join(', ')} were just booked by someone else.';

  @override
  String toString() => 'SeatsTakenException: $message';
}

enum BookingError {
  invalidSeats,
  notSignedIn,
  showNotActive,
  slotNotFound,
  slotCancelled,
  slotExpired,
  slotFull,
  bookingIdConflict,
}

/// Any other reason a booking was rejected. Nothing was written.
class BookingException implements Exception {
  final BookingError code;

  /// User-readable message.
  final String message;

  const BookingException(this.code, this.message);

  @override
  String toString() => 'BookingException(${code.name}): $message';
}
