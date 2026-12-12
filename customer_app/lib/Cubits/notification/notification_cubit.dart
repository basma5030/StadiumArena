import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../Repos/notification_repository.dart';
import 'notification_state.dart';

class NotificationCubit extends Cubit<NotificationState> {
  NotificationCubit(this._repository) : super(const NotificationState());

  final NotificationRepository _repository;
  StreamSubscription<List<CustomerNotification>>? _subscription;
  String? _userId;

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
    await super.close();
  }
}
