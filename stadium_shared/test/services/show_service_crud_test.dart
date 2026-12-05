import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late ShowService service;

  final showDate = DateTime(2026, 12, 12);

  ShowModel makeShow({String id = 'show-1', String title = 'Test Match'}) {
    return ShowModel(
      id: id,
      title: title,
      description: 'Test description',
      imageUrl: '',
      showDate: showDate,
      status: ShowStatus.active,
    );
  }

  SlotModel makeSlot({
    String id = 'slot-1',
    int hour = 10,
    List<int> bookedSeats = const [],
    int totalBooked = 0,
  }) {
    return SlotModel(
      id: id,
      label: 'Slot $id',
      startAt: DateTime(2026, 12, 12, hour),
      totalSeats: 47,
      bookedSeats: bookedSeats,
      totalBooked: totalBooked,
      status: totalBooked >= 47 ? SlotStatus.full : SlotStatus.available,
    );
  }

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = ShowService(firestore: firestore);
  });

  group('ShowService CRUD', () {
    test('creates a show with its slots', () async {
      await service.createShow(
        show: makeShow(),
        slots: [
          makeSlot(),
          makeSlot(id: 'slot-2', hour: 14),
        ],
      );

      final show = await firestore.collection('shows').doc('show-1').get();
      final slots = await firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots')
          .get();

      expect(show.exists, isTrue);
      expect(show.data()!['title'], 'Test Match');
      expect(show.data()!['titleLowercase'], 'test match');
      expect(slots.docs, hasLength(2));
    });

    test('updates show information', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await service.updateShow(makeShow(title: 'Updated Match'));

      final result = await service.getShow('show-1');

      expect(result!.title, 'Updated Match');
    });

    test('adds a slot to an existing show', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await service.addSlot(
        showId: 'show-1',
        slot: makeSlot(id: 'slot-2', hour: 14),
      );

      final slots = await service.watchSlots('show-1').first;

      expect(slots, hasLength(2));
    });

    test('updates slot label without changing booked seats', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots')
          .doc('slot-1')
          .update({
            'bookedSeats': [1, 2],
            'totalBooked': 2,
          });

      final updated = SlotModel(
        id: 'slot-1',
        label: 'Updated Slot',
        startAt: DateTime(2026, 12, 12, 11),
        totalSeats: 47,
        bookedSeats: const [],
        totalBooked: 0,
        status: SlotStatus.available,
      );

      await service.updateSlot(showId: 'show-1', slot: updated);

      final result = await service.watchSlots('show-1').first;

      expect(result.single.label, 'Updated Slot');
      expect(result.single.bookedSeats, [1, 2]);
      expect(result.single.totalBooked, 2);
    });

    test('deletes an empty slot', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await service.deleteSlot(showId: 'show-1', slotId: 'slot-1');

      final slots = await service.watchSlots('show-1').first;

      expect(slots, isEmpty);
    });

    test('does not delete a slot containing booked seats', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots')
          .doc('slot-1')
          .update({
            'bookedSeats': [1],
            'totalBooked': 1,
          });

      expect(
        () => service.deleteSlot(showId: 'show-1', slotId: 'slot-1'),
        throwsStateError,
      );
    });

    test('rejects more than five slots on the same day', () async {
      final slots = List.generate(
        6,
        (index) => makeSlot(id: 'slot-$index', hour: 8 + index),
      );

      expect(
        () => service.createShow(show: makeShow(), slots: slots),
        throwsArgumentError,
      );
    });

    test(
      'deletes a show and its slots when there are no confirmed bookings',
      () async {
        await service.createShow(show: makeShow(), slots: [makeSlot()]);

        await service.deleteShow('show-1');

        final show = await firestore.collection('shows').doc('show-1').get();
        final slots = await firestore
            .collection('shows')
            .doc('show-1')
            .collection('slots')
            .get();

        expect(show.exists, isFalse);
        expect(slots.docs, isEmpty);
      },
    );

    test('does not delete a show with confirmed bookings', () async {
      await service.createShow(show: makeShow(), slots: [makeSlot()]);

      await firestore.collection('bookings').doc('booking-1').set({
        'showId': 'show-1',
        'slotId': 'slot-1',
        'status': 'confirmed',
      });

      expect(() => service.deleteShow('show-1'), throwsStateError);

      final show = await firestore.collection('shows').doc('show-1').get();
      expect(show.exists, isTrue);
    });
  });
}
