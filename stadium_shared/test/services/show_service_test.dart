import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late ShowService service;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = ShowService(firestore: firestore);
  });

  group('ShowService.watchActiveShows', () {
    test('returns active shows ordered by newest createdAt first', () async {
      final shows = firestore.collection('shows');

      await shows.doc('old-show').set({
        'title': 'Old Show',
        'description': 'Old description',
        'imageUrl': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.active,
        'createdAt': DateTime(2026, 12, 1),
      });

      await shows.doc('new-show').set({
        'title': 'New Show',
        'description': 'New description',
        'imageUrl': '',
        'showDate': DateTime(2026, 12, 15),
        'status': ShowStatus.active,
        'createdAt': DateTime(2026, 12, 5),
      });

      await shows.doc('cancelled-show').set({
        'title': 'Cancelled Show',
        'description': 'Cancelled description',
        'imageUrl': '',
        'showDate': DateTime(2026, 12, 19),
        'status': ShowStatus.cancelled,
        'createdAt': DateTime(2026, 12, 6),
      });

      final result = await service.watchActiveShows().first;

      expect(result, hasLength(2));
      expect(result[0].id, 'new-show');
      expect(result[1].id, 'old-show');
      expect(result.every((show) => show.status == ShowStatus.active), isTrue);
    });

    test('returns an empty list when there are no active shows', () async {
      await firestore.collection('shows').doc('cancelled-show').set({
        'title': 'Cancelled Show',
        'description': '',
        'imageUrl': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.cancelled,
        'createdAt': DateTime(2026, 12, 1),
      });

      final result = await service.watchActiveShows().first;

      expect(result, isEmpty);
    });
  });

  group('ShowService.getShow', () {
    test('returns the requested show when it exists', () async {
      await firestore.collection('shows').doc('show-1').set({
        'title': 'Test Match',
        'description': 'Test description',
        'imageUrl': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.active,
      });

      final result = await service.getShow('show-1');

      expect(result, isNotNull);
      expect(result!.id, 'show-1');
      expect(result.title, 'Test Match');
    });

    test('returns null when the show does not exist', () async {
      final result = await service.getShow('missing-show');

      expect(result, isNull);
    });
  });

  group('ShowService.watchSlots', () {
    test('returns slots ordered by startAt ascending', () async {
      final slots = firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots');

      await slots.doc('evening').set({
        'label': 'Evening',
        'startAt': DateTime(2026, 12, 12, 19),
        'totalSeats': 47,
        'bookedSeats': [1, 2],
        'totalBooked': 2,
        'status': SlotStatus.available,
      });

      await slots.doc('morning').set({
        'label': 'Morning',
        'startAt': DateTime(2026, 12, 12, 10),
        'totalSeats': 47,
        'bookedSeats': [],
        'totalBooked': 0,
        'status': SlotStatus.available,
      });

      final result = await service.watchSlots('show-1').first;

      expect(result, hasLength(2));
      expect(result[0].id, 'morning');
      expect(result[1].id, 'evening');
      expect(result[0].availableSeats, 47);
      expect(result[1].availableSeats, 45);
    });

    test('returns an empty list when the show has no slots', () async {
      final result = await service.watchSlots('show-without-slots').first;

      expect(result, isEmpty);
    });
  });
}
