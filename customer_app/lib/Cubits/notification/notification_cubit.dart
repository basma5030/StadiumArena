import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../Repos/notification_repository.dart';
import 'notification_state.dart';

class NotificationCubit extends Cubit<NotificationState> {
  NotificationCubit(
    this._repository, {
    Stream<RemoteMessage>? foregroundMessages,
  }) : super(const NotificationState()) {
    _messageSubscription =
        (foregroundMessages ?? FirebaseMessaging.onMessage).listen(_onMessage);
  }

  final NotificationRepository _repository;
  StreamSubscription<List<CustomerNotification>>? _subscription;
  StreamSubscription<RemoteMessage>? _messageSubscription;
  String? _userId;

  void _onMessage(RemoteMessage message) {
    emit(state.copyWith(messages: [message, ...state.messages].take(100).toList()));
  }

  void watchNotifications(String userId) {
    if (_userId == userId && _subscription != null) return;
    _userId = userId;
    emit(state.copyWith(status: NotificationStatus.loading, clearError: true));
    _subscription?.cancel();
    _subscription = _repository.watchNotifications(userId).listen(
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
  }

  Future<void> markRead(String notificationId) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await _repository.markRead(userId, notificationId);
    } catch (error) {
      emit(state.copyWith(
        status: NotificationStatus.failure,
        errorMessage: error.toString(),
      ));
    }
  }

  Future<void> markAllRead() async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await _repository.markAllRead(userId);
    } catch (error) {
      emit(state.copyWith(
        status: NotificationStatus.failure,
        errorMessage: error.toString(),
      ));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _messageSubscription?.cancel();
    await super.close();
  }
}
