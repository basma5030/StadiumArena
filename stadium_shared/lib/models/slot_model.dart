import 'package:cloud_firestore/cloud_firestore.dart';

class SlotModel {
  final String id;
  final String label;
  final DateTime startAt;
  final int totalSeats;
  final List<int> bookedSeats;
  final int totalBooked;
  final String status;

  const SlotModel({
    required this.id,
    required this.label,
    required this.startAt,
    required this.totalSeats,
    required this.bookedSeats,
    required this.totalBooked,
    required this.status,
  });

  int get availableSeats => totalSeats - totalBooked;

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
    );
  }

  static DateTime _readDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;

    throw const FormatException('Invalid slot startAt value.');
  }

  Map<String, dynamic> toFirestore() {
    return {
      'label': label,
      'startAt': Timestamp.fromDate(startAt),
      'totalSeats': totalSeats,
      'bookedSeats': bookedSeats,
      'totalBooked': totalBooked,
      'status': status,
    };
  }
}
