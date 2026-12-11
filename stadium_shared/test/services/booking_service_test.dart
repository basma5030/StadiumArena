import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

Matcher throwsBookingError(BookingError code) => throwsA(
  isA<BookingException>().having((e) => e.code, 'code', code),
);

void main() {
  late FakeFirebaseFirestore firestore;
  late BookingService service;

  Future<void> seed({
    List<int> booked = const [],
    String slotStatus = SlotStatus.available,
    String showStatus = ShowStatus.active,
  }) async {
    await firestore.collection('shows').doc('show-1').set({
      'title': 'Match',
      'description': 'd',
      'imageBase64': '',
      'showDate': DateTime(2026, 12, 12),
      'status': showStatus,
      'createdAt': DateTime(2026, 12, 1),
      'titleLowercase': 'match',
      'slotCount': 1,
    });
    await firestore.doc('shows/show-1/slots/slot-1').set({
      'label': 'Evening',
      'startAt': DateTime(2026, 12, 12, 18),
      'totalSeats': 47,
      'bookedSeats': booked,
      'totalBooked': booked.length,
      'status': slotStatus,
    });
  }

  Future<SlotModel> readSlot() async =>
      SlotModel.fromFirestore(await firestore.doc('shows/show-1/slots/slot-1').get());

  Future<int> bookingCount() async =>
      (await firestore.collection('bookings').get()).docs.length;

  Future<BookingModel> book(
    List<int> seats, {
    String userId = 'alice',
    String? bookingId,
  }) => service.bookSeats(
    showId: 'show-1',
    slotId: 'slot-1',
    userId: userId,
    seats: seats,
    bookingId: bookingId,
  );

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = BookingService(firestore: firestore);
  });

  test('books one seat and updates the slot atomically', () async {
    await seed();

    final booking = await book([5]);

    final slot = await readSlot();
    final stored = BookingModel.fromFirestore(
      await firestore.collection('bookings').doc(booking.id).get(),
    );
    expect(slot.bookedSeats, [5]);
    expect(slot.totalBooked, 1);
    expect(slot.status, SlotStatus.available);
    expect(stored.userId, 'alice');
    expect(stored.seats, [5]);
    expect(stored.seatCount, 1);
    expect(stored.status, BookingStatus.confirmed);
    expect(stored.isValid, isTrue);
  });

  test('books several seats (sorted) and keeps counts consistent', () async {
    await seed(booked: [1]);

    final booking = await book([9, 3, 4]);

    final slot = await readSlot();
    expect(booking.seats, [3, 4, 9]);
    expect(booking.seatCount, 3);
    expect(slot.bookedSeats, [1, 3, 4, 9]);
    expect(slot.totalBooked, slot.bookedSeats.length);
  });

  test('marks the slot full when the 47th seat is booked', () async {
    await seed(booked: List.generate(46, (i) => i + 1));

    await book([47]);

    final slot = await readSlot();
    expect(slot.totalBooked, 47);
    expect(slot.status, SlotStatus.full);
  });

  test('rejects an already booked seat and writes nothing', () async {
    await seed(booked: [7]);

    await expectLater(
      book([6, 7]),
      throwsA(
        isA<SeatsTakenException>().having((e) => e.takenSeats, 'taken', [7]),
      ),
    );
    expect((await readSlot()).bookedSeats, [7]);
    expect(await bookingCount(), 0);
  });

  test('second user cannot book a seat the first user booked', () async {
    await seed();
    await book([10], userId: 'alice');

    await expectLater(
      book([10], userId: 'bob'),
      throwsA(isA<SeatsTakenException>()),
    );
    expect(await bookingCount(), 1);
  });

  test('concurrent users cannot both book the same seat', () async {
    await seed();

    // Start both requests before awaiting either result to exercise the race
    // at the BookingService boundary.
    final results = await Future.wait<Object>([
      book([10], userId: 'alice').then<Object>(
        (booking) => booking,
        onError: (Object error) => error,
      ),
      book([10], userId: 'bob').then<Object>(
        (booking) => booking,
        onError: (Object error) => error,
      ),
    ]);

    final successfulBookings = results.whereType<BookingModel>().toList();
    final rejectedBookings = results.whereType<SeatsTakenException>().toList();

    expect(successfulBookings, hasLength(1));
    expect(rejectedBookings, hasLength(1));

    final slot = await readSlot();
    expect(slot.bookedSeats, [10]);
    expect(slot.totalBooked, 1);
    expect(await bookingCount(), 1);

    final winner = successfulBookings.single;
    expect(['alice', 'bob'], contains(winner.userId));
  });

  test('two users booking different seats both succeed', () async {
    await seed();
    await book([1], userId: 'alice');
    await book([2], userId: 'bob');

    final slot = await readSlot();
    expect(slot.bookedSeats, [1, 2]);
    expect(await bookingCount(), 2);
  });

  test('rejects empty, duplicate and out-of-range seats', () async {
    await seed();

    await expectLater(book([]), throwsBookingError(BookingError.invalidSeats));
    await expectLater(
      book([3, 3]),
      throwsBookingError(BookingError.invalidSeats),
    );
    await expectLater(book([0]), throwsBookingError(BookingError.invalidSeats));
    await expectLater(
      book([48]),
      throwsBookingError(BookingError.invalidSeats),
    );
    expect(await bookingCount(), 0);
  });

  test('rejects a missing, cancelled or full slot', () async {
    await expectLater(book([1]), throwsBookingError(BookingError.showNotActive));

    await seed(slotStatus: SlotStatus.cancelled);
    await expectLater(book([1]), throwsBookingError(BookingError.slotCancelled));

    await seed(booked: List.generate(47, (i) => i + 1), slotStatus: 'full');
    await expectLater(book([1]), throwsBookingError(BookingError.slotFull));

    await firestore.doc('shows/show-1/slots/slot-1').delete();
    await expectLater(book([1]), throwsBookingError(BookingError.slotNotFound));
  });

  test('rejects booking on a cancelled show', () async {
    await seed(showStatus: ShowStatus.cancelled);
    await expectLater(book([1]), throwsBookingError(BookingError.showNotActive));
  });

  test('requires a user', () async {
    await seed();
    await expectLater(
      book([1], userId: ''),
      throwsBookingError(BookingError.notSignedIn),
    );
  });

  test('retrying with the same booking ID does not book twice', () async {
    await seed();

    final first = await book([4], bookingId: 'req-1');
    final retry = await book([4], bookingId: 'req-1');

    expect(retry.id, first.id);
    expect(await bookingCount(), 1);
    expect((await readSlot()).totalBooked, 1);
  });

  test('watchSlot emits live updates after a booking', () async {
    await seed();
    final updates = service.watchSlot('show-1', 'slot-1');

    expectLater(
      updates.map((slot) => slot.bookedSeats),
      emitsInOrder([<int>[], <int>[8]]),
    );
    await book([8]);
  });

  test('watchSlot reports a missing slot as an error', () async {
    await expectLater(
      service.watchSlot('show-1', 'nope'),
      emitsError(isA<BookingException>()),
    );
  });
}
