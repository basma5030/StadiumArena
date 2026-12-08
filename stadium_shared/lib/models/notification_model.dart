import '../models/show_model.dart';
import '../services/show_service.dart';


import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationModel {
  final String id;
  final String type;
  final String title;
  final String body;
  final String showId;
  final String slotId;
  final int totalBooked;
  final bool isRead;
  final DateTime? createdAt;

  const NotificationModel({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.showId,
    required this.slotId,
    required this.totalBooked,
    required this.isRead,
    this.createdAt,
  });

  bool get isBookingCreated => type == 'booking_created';

  bool get isBookingCancelled => type == 'booking_cancelled';

  factory NotificationModel.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> document,
      ) {
    final data = document.data();

    if (data == null) {
      throw StateError(
        'Notification document ${document.id} has no data.',
      );
    }

    return NotificationModel(
      id: document.id,
      type: data['type'] as String? ?? '',
      title: data['title'] as String? ?? '',
      body: data['body'] as String? ?? '',
      showId: data['showId'] as String? ?? '',
      slotId: data['slotId'] as String? ?? '',
      totalBooked: (data['totalBooked'] as num?)?.toInt() ?? 0,
      isRead: data['isRead'] as bool? ?? false,
      createdAt: _readOptionalDate(data['createdAt']),
    );
  }

  static DateTime? _readOptionalDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  NotificationModel copyWith({
    bool? isRead,
  }) {
    return NotificationModel(
      id: id,
      type: type,
      title: title,
      body: body,
      showId: showId,
      slotId: slotId,
      totalBooked: totalBooked,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'type': type,
      'title': title,
      'body': body,
      'showId': showId,
      'slotId': slotId,
      'totalBooked': totalBooked,
      'isRead': isRead,
      if (createdAt != null)
        'createdAt': Timestamp.fromDate(createdAt!),
    };
  }
}
