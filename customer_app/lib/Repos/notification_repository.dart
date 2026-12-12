import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/customer_notification_service.dart';

class CustomerNotification {
  const CustomerNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.isRead,
    required this.data,
    this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final bool isRead;
  final Map<String, dynamic> data;
  final DateTime? createdAt;

  factory CustomerNotification.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final timestamp = data['createdAt'];
    return CustomerNotification(
      id: document.id,
      title: data['title']?.toString() ?? 'Stadium Arena',
      body: data['body']?.toString() ?? '',
      isRead: data['isRead'] == true,
      data: Map<String, dynamic>.from(data),
      createdAt: timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }
}

/// Keeps Firestore notification access out of Widgets and Cubits.
class NotificationRepository {
  NotificationRepository({
    required CustomerNotificationService notificationService,
    FirebaseFirestore? firestore,
  }) : _notificationService = notificationService,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final CustomerNotificationService _notificationService;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _inbox(String userId) =>
      _firestore.collection('users').doc(userId).collection('notifications');

  Stream<List<CustomerNotification>> watchNotifications(String userId) {
    return _inbox(userId)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map(CustomerNotification.fromDocument)
            .toList(growable: false));
  }

  Future<void> markRead(String userId, String notificationId) async {
    await _inbox(userId).doc(notificationId).update({'isRead': true});
  }

  Future<void> markAllRead(String userId) async {
    final unread = await _inbox(userId)
        .where('isRead', isEqualTo: false)
        .get();
    if (unread.docs.isEmpty) return;
    final batch = _firestore.batch();
    for (final document in unread.docs) {
      batch.update(document.reference, {'isRead': true});
    }
    await batch.commit();
  }

  CustomerNotificationService get notificationService => _notificationService;
}
