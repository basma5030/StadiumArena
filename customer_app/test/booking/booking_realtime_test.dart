import 'dart:async';

import 'package:customer_app/booking/booking_controller.dart';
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
      'showDate': DateTime(2026, 12, 12),
      'status': ShowStatus.active,
      'createdAt': DateTime(2026, 12, 1),
      'titleLowercase': 'match',
      'slotCount': 1,
    });
    await firestore.doc('shows/show-1/slots/slot-1').set({
      'label': 'Evening',
      'startAt': DateTime(2026, 12, 12, 18),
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

  test('two customer sessions receive each other booking in real time', () async {
    await seed();

    // Two independent booking controllers represent two signed-in customers
    // watching the same Firestore slot document.
    final alice = BookingController(
      service: service,
      showId: 'show-1',
      slotId: 'slot-1',
      userId: 'alice',
    );
    final bob = BookingController(
      service: service,
      showId: 'show-1',
      slotId: 'slot-1',
      userId: 'bob',
    );

    try {
      await Future.wait([waitUntilReady(alice), waitUntilReady(bob)]);
      expect(alice.slot!.bookedSeats, isEmpty);
      expect(bob.slot!.bookedSeats, isEmpty);

      // Start observing Bob's stream before Alice commits the booking.
      final bobSeesBooking = Completer<void>();
      late void Function() bobListener;
      bobListener = () {
        if (bob.slot?.bookedSeats.contains(12) == true &&
            !bobSeesBooking.isCompleted) {
          bob.removeListener(bobListener);
          bobSeesBooking.complete();
        }
      };
      bob.addListener(bobListener);

      alice.toggleSeat(12);
      final booking = await alice.confirm();

      expect(booking, isNotNull);
      expect(booking!.seats, [12]);
      await bobSeesBooking.future.timeout(const Duration(seconds: 5));

      // Bob's independent listener now has the committed state, and the
      // controller refuses to select that seat.
      expect(bob.slot!.bookedSeats, contains(12));
      expect(bob.slot!.availableSeats, 46);
      bob.toggleSeat(12);
      expect(bob.selectedSeats, isEmpty);
    } finally {
      alice.dispose();
      bob.dispose();
    }
  });
}
