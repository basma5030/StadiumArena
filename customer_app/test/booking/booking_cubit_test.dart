import 'dart:async';

import 'package:customer_app/booking/booking_controller.dart';
import 'package:customer_app/booking/booking_cubit.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late BookingService service;

  Future<void> seed() async {
    await firestore.collection('shows').doc('show-1').set({
      'title': 'Match',
      'description': 'd',
      'imageBase64': '',
      'showDate': DateTime.now().add(const Duration(days: 30)),
      'status': ShowStatus.active,
      'createdAt': DateTime(2026, 12, 1),
      'titleLowercase': 'match',
      'slotCount': 1,
    });
    await firestore.doc('shows/show-1/slots/slot-1').set({
      'label': 'Evening',
      'startAt': DateTime.now().add(const Duration(days: 30, hours: 18)),
      'totalSeats': 47,
      'bookedSeats': <int>[],
      'totalBooked': 0,
      'status': SlotStatus.available,
    });
  }

  Future<void> waitUntilReady(BookingController controller) async {
    if (controller.status == BookingLoadStatus.ready) return;
    final ready = Completer<void>();
    late void Function() listener;
    listener = () {
      if (controller.status == BookingLoadStatus.ready &&
          !ready.isCompleted) {
        controller.removeListener(listener);
        ready.complete();
      }
    };
    controller.addListener(listener);
    await ready.future.timeout(const Duration(seconds: 5));
  }

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = BookingService(firestore: firestore);
  });

  test('emits submitting then success when selected seats are booked', () async {
    await seed();
    final controller = BookingController(
      service: service,
      showId: 'show-1',
      slotId: 'slot-1',
      userId: 'alice',
    );
    final cubit = BookingCubit(controller: controller);

    try {
      await waitUntilReady(controller);
      controller.toggleSeat(14);

      final successState = cubit.stream.firstWhere(
        (state) => state.status == BookingActionStatus.success,
      );
      await cubit.confirm();

      final result = await successState.timeout(const Duration(seconds: 5));
      expect(result.booking?.seats, [14]);
      expect(cubit.state.status, BookingActionStatus.success);

      final slot = SlotModel.fromFirestore(
        await firestore.doc('shows/show-1/slots/slot-1').get(),
      );
      expect(slot.bookedSeats, [14]);
    } finally {
      await cubit.close();
      controller.dispose();
    }
  });

  test('emits a failure state when no seat has been selected', () async {
    await seed();
    final controller = BookingController(
      service: service,
      showId: 'show-1',
      slotId: 'slot-1',
      userId: 'alice',
    );
    final cubit = BookingCubit(controller: controller);

    try {
      await waitUntilReady(controller);
      await cubit.confirm();

      expect(cubit.state.status, BookingActionStatus.failure);
      expect(cubit.state.message, contains('select'));
    } finally {
      await cubit.close();
      controller.dispose();
    }
  });
}
