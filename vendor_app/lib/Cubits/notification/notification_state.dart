import 'package:firebase_messaging/firebase_messaging.dart';

import '../../notifications/vendor_notification_service.dart';

enum NotificationStatus { initial, loading, success, failure }

class NotificationState {
  const NotificationState({
    this.status = NotificationStatus.initial,
    this.notifications = const [],
    this.messages = const [],
    this.errorMessage,
  });

  final NotificationStatus status;
  final List<VendorNotification> notifications;
  /// FCM messages received while the Vendor app is in the foreground.
  final List<RemoteMessage> messages;
  final String? errorMessage;

  int get unreadCount => notifications.where((item) => !item.isRead).length;

  NotificationState copyWith({
    NotificationStatus? status,
    List<VendorNotification>? notifications,
    List<RemoteMessage>? messages,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotificationState(
      status: status ?? this.status,
      notifications: notifications ?? this.notifications,
      messages: messages ?? this.messages,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
