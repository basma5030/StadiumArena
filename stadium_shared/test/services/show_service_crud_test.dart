import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

Matcher throwsShowError(ShowServiceError code) => throwsA(
  isA<ShowServiceException>().having((e) => e.code, 'code', code),
);

void main() {
  late FakeFirebaseFirestore firestore;
  late ShowService service;

  final showDate = DateTime(2026, 12, 12);
  const tinyImage = 'aGVsbG8='; // "hello" in Base64.

  ShowModel makeShow({
    String id = 'show-1',
    String title = 'Test Match',
    DateTime? date,
    String image = tinyImage,
  }) {
    return ShowModel(
      id: id,
      title: title,
      description: 'Test description',
      imageBase64: image,
      showDate: date ?? showDate,
      status: ShowStatus.active,
    );
  }

  SlotModel makeSlot({String id = 'slot-1', int hour = 10, DateTime? day}) {
    final base = day ?? showDate;
    return SlotModel.newEmpty(
      id: id,
      label: 'Slot $id',
      startAt: DateTime(base.year, base.month, base.day, hour),
    );
  }

  Future<void> bookSeats(String slotId, List<int> seats) {
    return firestore
        .collection('shows')
        .doc('show-1')
        .collection('slots')
        .doc(slotId)
        .update({'bookedSeats': seats, 'totalBooked': seats.length});
  }

  Future<Map<String, dynamic>> showData() async =>
      (await firestore.collection('shows').doc('show-1').get()).data()!;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = ShowService(firestore: firestore);
  });

  group('createShow', () {
    test('creates a show with its slots and slotCount', () async {
      await service.createShow(
        show: makeShow(),
        slots: [makeSlot(), makeSlot(id: 'slot-2', hour: 14)],
      );

      final data = await showData();
      final slots = await service.watchSlots('show-1').first;

      expect(data['title'], 'Test Match');
      expect(data['titleLowercase'], 'test match');
      expect(data['imageBase64'], tinyImage);
      expect(data['slotCount'], 2);
      expect(data['status'], ShowStatus.active);
      expect(slots, hasLength(2));
      expect(slots.every((s) => s.totalSeats == 47), isTrue);
    });

    test('rejects initial slots with IDs outside the fixed range', () async {
      await expectLater(
        service.createShow(
          show: makeShow(),
          slots: [makeSlot(id: 'legacy-random-id')],
        ),
        throwsShowError(ShowServiceError.slotLimitReached),
      );
    });

    test('rejects creating a show without initial slots', () async {
      await expectLater(
        service.createShow(show: makeShow()),
        throwsShowError(ShowServiceError.invalidData),
      );
      expect(
        (await firestore.collection('shows').doc('show-1').get()).exists,
        isFalse,
      );
    });

    test('rejects an existing show ID instead of overwriting it', () async {
      await service.createShow(
        show: makeShow(title: 'Original'),
        slots: [makeSlot()],
      );

      await expectLater(
        service.createShow(
          show: makeShow(title: 'Overwrite'),
          slots: [makeSlot()],
        ),
        throwsShowError(ShowServiceError.alreadyExists),
      );
      expect((await showData())['title'], 'Original');
    });

    test('rejects 6 slots', () async {
      final slots = List.generate(6, (i) => makeSlot(id: 's$i', hour: 8 + i));
      await expectLater(
        service.createShow(show: makeShow(), slots: slots),
        throwsShowError(ShowServiceError.slotLimitReached),
      );
    });

    test('rejects 6 slots even when they are on different days', () async {
      final slots = List.generate(
        6,
        (i) => makeSlot(id: 's$i', day: showDate.add(Duration(days: i))),
      );
      await expectLater(
        service.createShow(show: makeShow(), slots: slots),
        throwsShowError(ShowServiceError.slotLimitReached),
      );
    });

    test('rejects a slot outside the show day', () async {
      await expectLater(
        service.createShow(
          show: makeShow(),
          slots: [makeSlot(day: DateTime(2026, 12, 13))],
        ),
        throwsShowError(ShowServiceError.slotOutsideShowDate),
      );
    });

    test('rejects duplicate slot IDs in the same request', () async {
      await expectLater(
        service.createShow(
          show: makeShow(),
          slots: [makeSlot(), makeSlot(hour: 12)],
        ),
        throwsShowError(ShowServiceError.alreadyExists),
      );
    });

    test('rejects a slot with capacity other than 47', () async {
      final slot = makeSlot().copyWith(totalSeats: 50);
      await expectLater(
        service.createShow(show: makeShow(), slots: [slot]),
        throwsShowError(ShowServiceError.invalidData),
      );
    });

    test('rejects a new slot that starts with booked seats', () async {
      final slot = makeSlot().copyWith(bookedSeats: [1], totalBooked: 1);
      await expectLater(
        service.createShow(show: makeShow(), slots: [slot]),
        throwsShowError(ShowServiceError.invalidData),
      );
    });

    test('requires an image', () async {
      await expectLater(
        service.createShow(show: makeShow(image: '')),
        throwsShowError(ShowServiceError.imageRequired),
      );
    });

    test('rejects an image larger than 700 KB', () async {
      final big = 'A' * (StadiumLimits.maxImageBase64Bytes + 1);
      await expectLater(
        service.createShow(show: makeShow(image: big)),
        throwsShowError(ShowServiceError.imageTooLarge),
      );
    });
  });

  group('updateShow', () {
    test('updates show information and keeps createdAt', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      final before = await showData();

      await service.updateShow(makeShow(title: 'Updated Match'));

      final after = await showData();
      expect(after['title'], 'Updated Match');
      expect(after['titleLowercase'], 'updated match');
      expect(after['createdAt'], before['createdAt']);
      expect(after['slotCount'], 1);
    });

    test('stores and clears the optional edit reason', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await service.updateShow(makeShow(title: 'Updated Match'), editReason: 'Venue access changed');
      expect((await showData())['lastEditReason'], 'Venue access changed');
      await service.updateShow(makeShow(title: 'Updated Again'));
      expect((await showData())['lastEditReason'], '');
    });

    test('moves slots to the new date when nothing is booked', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot(hour: 15)]);

      await service.updateShow(makeShow(date: DateTime(2026, 12, 20)));

      final slot = (await service.watchSlots('show-1').first).single;
      expect(slot.startAt, DateTime(2026, 12, 20, 15));
    });

    test('refuses to change the date when seats are booked', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await bookSeats('slot-1', [1]);

      await expectLater(
        service.updateShow(makeShow(date: DateTime(2026, 12, 20))),
        throwsShowError(ShowServiceError.slotHasBookings),
      );
    });

    test('removes legacy imageUrl field', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await firestore.collection('shows').doc('show-1').update({
        'imageUrl': 'https://old',
      });

      await service.updateShow(makeShow());

      expect((await showData()).containsKey('imageUrl'), isFalse);
    });
  });

  group('addSlot', () {
    test('rejects slot IDs outside the fixed five-ID range', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await expectLater(
        service.addSlot(showId: 'show-1', slot: makeSlot(id: 'random-id')),
        throwsShowError(ShowServiceError.slotLimitReached),
      );
    });

    test('allocates the first free stable slot ID and reuses a deleted ID', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      expect(await service.nextAvailableSlotId('show-1'), 'slot-2');
      await service.addSlot(
        showId: 'show-1',
        slot: makeSlot(id: 'slot-2', hour: 14),
      );
      await service.addSlot(
        showId: 'show-1',
        slot: makeSlot(id: 'slot-3', hour: 16),
      );
      expect(await service.nextAvailableSlotId('show-1'), 'slot-4');
      await service.deleteSlot(showId: 'show-1', slotId: 'slot-1');
      expect(await service.nextAvailableSlotId('show-1'), 'slot-1');
    });

    test('adds a slot and increments slotCount', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await service.addSlot(
        showId: 'show-1',
        slot: makeSlot(id: 'slot-2', hour: 14),
      );

      expect(await service.watchSlots('show-1').first, hasLength(2));
      expect((await showData())['slotCount'], 2);
    });

    test('rejects the 6th slot for the show', () async {
      await service.createShow(
        show: makeShow(),
        slots: List.generate(5, (i) => makeSlot(id: 'slot-${i + 1}', hour: 8 + i)),
      );

      await expectLater(
        service.addSlot(showId: 'show-1', slot: makeSlot(id: 'slot-6', hour: 20)),
        throwsShowError(ShowServiceError.slotLimitReached),
      );
    });

    test('rejects an existing slot ID', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await expectLater(
        service.addSlot(showId: 'show-1', slot: makeSlot(hour: 18)),
        throwsShowError(ShowServiceError.alreadyExists),
      );
    });

    test('rejects a time outside the show day', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await expectLater(
        service.addSlot(
          showId: 'show-1',
          slot: makeSlot(id: 'slot-2', day: DateTime(2026, 12, 11)),
        ),
        throwsShowError(ShowServiceError.slotOutsideShowDate),
      );
    });
  });

  group('updateSlot', () {
    test('updates label and time when nothing is booked', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await service.updateSlot(
        showId: 'show-1',
        slot: makeSlot(hour: 11).copyWith(label: 'Updated'),
      );

      final slot = (await service.watchSlots('show-1').first).single;
      expect(slot.label, 'Updated');
      expect(slot.startAt, DateTime(2026, 12, 12, 11));
    });

    test('updates only the label of a booked slot', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await bookSeats('slot-1', [1, 2]);

      await service.updateSlot(
        showId: 'show-1',
        slot: makeSlot().copyWith(label: 'Renamed'),
      );

      final slot = (await service.watchSlots('show-1').first).single;
      expect(slot.label, 'Renamed');
      expect(slot.bookedSeats, [1, 2]);
      expect(slot.totalBooked, 2);
    });

    test('rejects a time change on a booked slot', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await bookSeats('slot-1', [1]);

      await expectLater(
        service.updateSlot(showId: 'show-1', slot: makeSlot(hour: 11)),
        throwsShowError(ShowServiceError.slotHasBookings),
      );
    });

    test('ignores booking fields sent by the caller', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await service.updateSlot(
        showId: 'show-1',
        slot: makeSlot().copyWith(
          totalSeats: 99,
          bookedSeats: [5],
          totalBooked: 1,
        ),
      );

      final slot = (await service.watchSlots('show-1').first).single;
      expect(slot.totalSeats, 47);
      expect(slot.bookedSeats, isEmpty);
      expect(slot.totalBooked, 0);
    });
  });

  group('deleteSlot / cancelSlot', () {
    test('deletes an empty slot and decrements slotCount', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await service.deleteSlot(showId: 'show-1', slotId: 'slot-1');

      expect(await service.watchSlots('show-1').first, isEmpty);
      expect((await showData())['slotCount'], 0);
    });

    test('does not delete a slot containing booked seats', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await bookSeats('slot-1', [1]);

      await expectLater(
        service.deleteSlot(showId: 'show-1', slotId: 'slot-1'),
        throwsShowError(ShowServiceError.slotHasBookings),
      );
    });

    test('cancels a booked slot and keeps its seats', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);
      await bookSeats('slot-1', [3]);

      await service.cancelSlot(showId: 'show-1', slotId: 'slot-1');

      final slot = (await service.watchSlots('show-1').first).single;
      expect(slot.status, SlotStatus.cancelled);
      expect(slot.bookedSeats, [3]);
    });
  });

  group('deleteShow', () {
    test('hard-deletes a show without bookings', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      final result = await service.deleteShow('show-1');

      final show = await firestore.collection('shows').doc('show-1').get();
      final slots = await firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots')
          .get();
      expect(result, ShowDeletionResult.deleted);
      expect(show.exists, isFalse);
      expect(slots.docs, isEmpty);
    });

    test('soft-deletes a show with booked seats', () async {
      await service.createShow(
        show: makeShow(),
        slots: [makeSlot(), makeSlot(id: 'slot-2', hour: 14)],
      );
      await bookSeats('slot-1', [1, 2]);
      await firestore.collection('bookings').doc('booking-1').set({
        'showId': 'show-1',
        'slotId': 'slot-1',
        'status': 'confirmed',
      });

      final result = await service.deleteShow('show-1');

      final slots = await firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots')
          .get();
      final booking = await firestore
          .collection('bookings')
          .doc('booking-1')
          .get();

      expect(result, ShowDeletionResult.cancelled);
      expect((await showData())['status'], ShowStatus.cancelled);
      expect(slots.docs, hasLength(2));
      expect(
        slots.docs.every((d) => d.data()['status'] == SlotStatus.cancelled),
        isTrue,
      );
      expect(slots.docs.first.data()['bookedSeats'], [1, 2]);
      expect(booking.exists, isTrue);
      // Vendor history includes cancelled shows; customer discovery does not.
      final vendorShows = await service.watchVendorShows().first;
      expect(vendorShows, hasLength(1));
      expect(vendorShows.single.status, ShowStatus.cancelled);
      expect(await service.watchActiveShows().first, isEmpty);
    });
  });
}
