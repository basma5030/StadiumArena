import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../Repos/notification_repository.dart';
import '../../notifications/vendor_notification_service.dart';
import 'notification_state.dart';

class NotificationCubit extends Cubit<NotificationState> {
  NotificationCubit(this._repository) : super(const NotificationState()) {
    _messageSubscription = FirebaseMessaging.onMessage.listen(_onMessage);
  }

  final NotificationRepository _repository;
  StreamSubscription<List<VendorNotification>>? _subscription;
  StreamSubscription<RemoteMessage>? _messageSubscription;

  void _onMessage(RemoteMessage message) {
    emit(state.copyWith(messages: [message, ...state.messages].take(100).toList()));
  }

  Future<void> loadNotifications() async {
    emit(state.copyWith(status: NotificationStatus.loading, clearError: true));
    try {
      await _repository.refresh();
      await _subscription?.cancel();
      _subscription = _repository.watchNotifications().listen(
        (notifications) => emit(state.copyWith(
          status: NotificationStatus.success,
          notifications: notifications,
          clearError: true,
        )),
        onError: (Object error) => emit(state.copyWith(
          status: NotificationStatus.failure,
          errorMessage: error.toString(),
        )),
      );
    } catch (error) {
      emit(state.copyWith(
        status: NotificationStatus.failure,
        errorMessage: error.toString(),
      ));
    }
  }

  Future<void> markRead(String id) => _repository.markRead(id);

  Future<void> markAllRead() => _repository.markAllRead();

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _messageSubscription?.cancel();
    await super.close();
  }
}
