import 'package:cloud_firestore/cloud_firestore.dart';

/// A time slot stored at `shows/{showId}/slots/{slotId}`.
///
/// `bookedSeats` / `totalBooked` / `status` (available ↔ full) are owned by
/// the booking transaction (Member 5). The vendor may only change `label`,
/// `startAt` (when nothing is booked) and set `status` to `cancelled`.
class SlotModel {
  final String id;
  final String label;
  final DateTime startAt;
  final int totalSeats;
  final List<int> bookedSeats;
  final int totalBooked;
  final String status;
  final DateTime? updatedAt;

  const SlotModel({
    required this.id,
    required this.label,
    required this.startAt,
    required this.totalSeats,
    required this.bookedSeats,
    required this.totalBooked,
    required this.status,
    this.updatedAt,
  });

  /// A brand-new empty slot with the fixed capacity of 47 seats.
  factory SlotModel.newEmpty({
    required String id,
    required String label,
    required DateTime startAt,
  }) {
    return SlotModel(
      id: id,
      label: label,
      startAt: startAt,
      totalSeats: 47,
      bookedSeats: const [],
      totalBooked: 0,
      status: 'available',
    );
  }

  int get availableSeats => totalSeats - totalBooked;
  bool get hasBookings => totalBooked > 0 || bookedSeats.isNotEmpty;
  bool get isCancelled => status == 'cancelled';
  bool get isFull => status == 'full';

  factory SlotModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    if (data == null) {
      throw StateError('Slot document ${document.id} has no data.');
    }

    final rawSeats = data['bookedSeats'];

    return SlotModel(
      id: document.id,
      label: data['label'] as String? ?? '',
      startAt: _readDate(data['startAt']),
      totalSeats: (data['totalSeats'] as num?)?.toInt() ?? 47,
      bookedSeats: rawSeats is List
          ? rawSeats.map((seat) => (seat as num).toInt()).toList()
          : const [],
      totalBooked: (data['totalBooked'] as num?)?.toInt() ?? 0,
      status: data['status'] as String? ?? '',
      updatedAt: _readOptionalDate(data['updatedAt']),
    );
  }

  static DateTime _readDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;

    throw const FormatException('Invalid slot startAt value.');
  }

  static DateTime? _readOptionalDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  Map<String, dynamic> toFirestore() {
    return {
      'label': label,
      'startAt': Timestamp.fromDate(startAt),
      'totalSeats': totalSeats,
      'bookedSeats': bookedSeats,
      'totalBooked': totalBooked,
      'status': status,
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
    };
  }

  SlotModel copyWith({
    String? id,
    String? label,
    DateTime? startAt,
    int? totalSeats,
    List<int>? bookedSeats,
    int? totalBooked,
    String? status,
    DateTime? updatedAt,
  }) {
    return SlotModel(
      id: id ?? this.id,
      label: label ?? this.label,
      startAt: startAt ?? this.startAt,
      totalSeats: totalSeats ?? this.totalSeats,
      bookedSeats: bookedSeats ?? this.bookedSeats,
      totalBooked: totalBooked ?? this.totalBooked,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
