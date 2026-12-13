import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stadium_shared/stadium_shared.dart';
import 'package:vendor_app/notifications/booking_totals_store.dart';
import 'package:vendor_app/notifications/booking_watcher.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeFirebaseFirestore firestore;
  late ShowService shows;
  late BookingService bookings;
  late FakeNotifier notifier;
  late BookingWatcher watcher;

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
    shows = ShowService(firestore: firestore);
    // Keep watcher tests deterministic: the fixtures represent a future slot
    // relative to this fixed test clock, regardless of the machine's date.
    bookings = BookingService(
      firestore: firestore,
      clock: () => DateTime(2026, 12, 1),
    );
    notifier = FakeNotifier();
    watcher = BookingWatcher(service: shows, notifier: notifier);

    await shows.createShow(
      show: ShowModel(
        id: 'show-1',
        title: 'Derby',
        description: 'Big match',
        imageBase64: 'aGVsbG8=',
        showDate: DateTime(2026, 12, 12),
        status: ShowStatus.active,
      ),
      slots: [
        SlotModel.newEmpty(
          id: 'slot-1',
          label: 'Evening',
          startAt: DateTime(2026, 12, 12, 18),
        ),
      ],
    );
  });

  tearDown(() => watcher.stop());

  Future<void> book(List<int> seats, {String user = 'alice'}) =>
      bookings.bookSeats(
        showId: 'show-1',
        slotId: 'slot-1',
        userId: user,
        seats: seats,
      );

  test('no notification on start, even if seats are already booked', () async {
    await book([1, 2]);

    await watcher.start();
    await settle();

    expect(notifier.bodies, isEmpty);
  });

  test('notifies after each successful booking with the total', () async {
    await watcher.start();
    await settle();

    await book([5]);
    await settle();
    await book([6, 7], user: 'bob');
    await settle();

    expect(notifier.titles, ['New booking: Derby', 'New booking: Derby']);
    expect(notifier.bodies[0], contains('1 new seat booked'));
    expect(notifier.bodies[0], contains('Total booked 1/47'));
    expect(notifier.bodies[1], contains('2 new seats booked'));
    expect(notifier.bodies[1], contains('Total booked 3/47'));
  });

  test('local booking notifications are saved in the vendor inbox', () async {
    SharedPreferences.setMockInitialValues({});
    await watcher.start();
    await settle();

    await book([8, 9]);
    await settle();

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('vendor_notifications_v1');
    expect(raw, isNotNull);
    final saved = (jsonDecode(raw!) as List).cast<Map<String, dynamic>>();
    expect(saved, hasLength(1));
    expect(saved.single['title'], 'New booking: Derby');
    expect(saved.single['body'], contains('2 new seats booked'));
    expect(saved.single['data']['type'], 'booking_created');
    expect(saved.single['data']['showId'], 'show-1');
    expect(saved.single['data']['slotId'], 'slot-1');
  });

  test('a failed booking does not notify', () async {
    await watcher.start();
    await settle();
    await book([5]);
    await settle();

    await expectLater(book([5], user: 'bob'), throwsA(isA<SeatsTakenException>()));
    await settle();

    expect(notifier.bodies, hasLength(1));
  });

  test('editing a slot label does not notify', () async {
    await watcher.start();
    await settle();

    await shows.updateSlot(
      showId: 'show-1',
      slot: SlotModel.newEmpty(
        id: 'slot-1',
        label: 'Renamed',
        startAt: DateTime(2026, 12, 12, 18),
      ),
    );
    await settle();

    expect(notifier.bodies, isEmpty);
  });

  test('a slot added later is watched too', () async {
    await watcher.start();
    await settle();

    await shows.addSlot(
      showId: 'show-1',
      slot: SlotModel.newEmpty(
        id: 'slot-2',
        label: 'Night',
        startAt: DateTime(2026, 12, 12, 21),
      ),
    );
    await settle();
    await bookings.bookSeats(
      showId: 'show-1',
      slotId: 'slot-2',
      userId: 'alice',
      seats: [10],
    );
    await settle();

    expect(notifier.bodies.single, startsWith('Night:'));
  });

  test('bookings made while the app was closed are notified on start',
      () async {
    // Last time the app ran, slot-1 had 0 booked seats.
    final store = MemoryBookingTotalsStore({'show-1/slot-1': 0});
    await book([1, 2]); // booked while the app was closed

    await watcher.stop();
    watcher = BookingWatcher(service: shows, notifier: notifier, store: store);
    await watcher.start();
    await settle();

    expect(notifier.bodies.single, contains('2 new seats booked'));
    expect(store.read('show-1/slot-1'), 2);

    // Restarting again with nothing new does not repeat it.
    await watcher.stop();
    watcher = BookingWatcher(service: shows, notifier: notifier, store: store);
    await watcher.start();
    await settle();
    expect(notifier.bodies, hasLength(1));
  });
}
