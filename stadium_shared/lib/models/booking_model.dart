import 'package:cloud_firestore/cloud_firestore.dart';

import '../firestore_constants.dart';

/// A confirmed booking stored at `bookings/{bookingId}`.
///
/// Created only inside [BookingService.bookSeats] together with the slot
/// update, in one Firestore transaction. There is no cancellation in the
/// current design, so `status` is always `confirmed`.
class BookingModel {
  final String id;
  final String userId;
  final String showId;
  final String slotId;

  /// Unique seat numbers in 1..47, sorted ascending.
  final List<int> seats;
  final int seatCount;
  final String status;
  final DateTime? createdAt;

  /// Immutable display details captured when the booking is confirmed.
  final String? showTitle;
  final DateTime? showDate;
  final String? slotLabel;
  final DateTime? slotStartAt;

  const BookingModel({
    required this.id,
    required this.userId,
    required this.showId,
    required this.slotId,
    required this.seats,
    required this.seatCount,
    required this.status,
    this.createdAt,
    this.showTitle,
    this.showDate,
    this.slotLabel,
    this.slotStartAt,
  });

  factory BookingModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    if (data == null) {
      throw StateError('Booking document ${document.id} has no data.');
    }

    final rawSeats = data['seats'];
    if (rawSeats is! List) {
      throw FormatException('Booking ${document.id} has invalid seats.');
    }

    final createdAt = data['createdAt'];

    return BookingModel(
      id: document.id,
      userId: data['userId'] as String? ?? '',
      showId: data['showId'] as String? ?? '',
      slotId: data['slotId'] as String? ?? '',
      seats: rawSeats.map((seat) => (seat as num).toInt()).toList(),
      seatCount: (data['seatCount'] as num?)?.toInt() ?? rawSeats.length,
      status: data['status'] as String? ?? '',
      createdAt: _readOptionalDate(createdAt),
      showTitle: data['showTitle'] as String?,
      showDate: _readOptionalDate(data['showDate']),
      slotLabel: data['slotLabel'] as String?,
      slotStartAt: _readOptionalDate(data['slotStartAt']),
    );
  }

  static DateTime? _readOptionalDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'showId': showId,
      'slotId': slotId,
      'seats': seats,
      'seatCount': seatCount,
      'status': status,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
      if (showTitle != null) 'showTitle': showTitle,
      if (showDate != null) 'showDate': Timestamp.fromDate(showDate!),
      if (slotLabel != null) 'slotLabel': slotLabel,
      if (slotStartAt != null) 'slotStartAt': Timestamp.fromDate(slotStartAt!),
    };
  }

  /// Returns the seats sorted, or throws [ArgumentError] when the list is
  /// empty, has duplicates, or contains numbers outside 1..47.
  static List<int> validateSeats(List<int> seats) {
    if (seats.isEmpty) {
      throw ArgumentError('Choose at least one seat.');
    }
    if (seats.toSet().length != seats.length) {
      throw ArgumentError('The same seat was chosen twice.');
    }
    for (final seat in seats) {
      if (seat < StadiumLimits.minSeatNumber ||
          seat > StadiumLimits.maxSeatNumber) {
        throw ArgumentError(
          'Seat $seat is not valid. Seats are numbered '
          '${StadiumLimits.minSeatNumber}-${StadiumLimits.maxSeatNumber}.',
        );
      }
    }
    return [...seats]..sort();
  }

  /// True when this model satisfies the booking contract.
  bool get isValid {
    try {
      validateSeats(seats);
    } on ArgumentError {
      return false;
    }
    return userId.isNotEmpty &&
        showId.isNotEmpty &&
        slotId.isNotEmpty &&
        seatCount == seats.length &&
        status == BookingStatus.confirmed;
  }
}
