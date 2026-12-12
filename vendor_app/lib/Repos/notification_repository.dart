import 'dart:async';

import '../notifications/vendor_notification_service.dart';

/// Adapts the existing per-installation inbox service to the repository
/// contract consumed by NotificationCubit.
class NotificationRepository {
  NotificationRepository(this._service);

  final VendorNotificationService _service;

  Stream<List<VendorNotification>> watchNotifications() {
    late StreamController<List<VendorNotification>> controller;
    void publish() {
      if (!controller.isClosed) controller.add(_service.items);
    }

    controller = StreamController<List<VendorNotification>>(
      onListen: () {
        _service.addListener(publish);
        publish();
      },
      onCancel: () => _service.removeListener(publish),
    );
    return controller.stream;
  }

  Future<void> markRead(String id) => _service.markRead(id);

  Future<void> markAllRead() => _service.markAllRead();

  Future<void> refresh() => _service.refresh();
}
