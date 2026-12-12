import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'booking_controller.dart';

enum BookingActionStatus { initial, submitting, success, failure }

class BookingActionState {
  const BookingActionState({
    this.status = BookingActionStatus.initial,
    this.booking,
    this.message,
  });

  final BookingActionStatus status;
  final BookingModel? booking;
  final String? message;
}

/// Handles the confirmation action while BookingController (Provider)
/// continues to own the live slot and local seat-selection state.
class BookingCubit extends Cubit<BookingActionState> {
  BookingCubit({required BookingController controller})
      : _controller = controller,
        super(const BookingActionState());

  final BookingController _controller;

  Future<void> confirm() async {
    if (state.status == BookingActionStatus.submitting) return;

    emit(const BookingActionState(status: BookingActionStatus.submitting));
    final booking = await _controller.confirm();
    final message = _controller.takeNotice();

    if (booking != null) {
      emit(
        BookingActionState(
          status: BookingActionStatus.success,
          booking: booking,
        ),
      );
    } else {
      emit(
        BookingActionState(
          status: BookingActionStatus.failure,
          message: message ?? 'Booking could not be completed. Please try again.',
        ),
      );
    }
  }

  void reset() {
    if (state.status != BookingActionStatus.submitting) {
      emit(const BookingActionState());
    }
  }
}
