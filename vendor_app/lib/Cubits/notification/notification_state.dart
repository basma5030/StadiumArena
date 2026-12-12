import '../../notifications/vendor_notification_service.dart';

enum NotificationStatus { initial, loading, success, failure }

class NotificationState {
  const NotificationState({
    this.status = NotificationStatus.initial,
    this.notifications = const [],
    this.errorMessage,
  });

  final NotificationStatus status;
  final List<VendorNotification> notifications;
  final String? errorMessage;

  int get unreadCount => notifications.where((item) => !item.isRead).length;

  NotificationState copyWith({
    NotificationStatus? status,
    List<VendorNotification>? notifications,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotificationState(
      status: status ?? this.status,
      notifications: notifications ?? this.notifications,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
