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

  group('ShowService.createShow', () {
    final show = ShowModel(
      id: 'new-show',
      title: 'Final Match',
      description: 'Championship final',
      imageBase64: 'aGVsbG8=',
      showDate: DateTime(2030, 12, 12),
      status: ShowStatus.active,
    );

    test('rejects creating a show without an initial slot', () async {
      await expectLater(
        service.createShow(show: show),
        throwsA(
          isA<ShowServiceException>().having(
            (error) => error.code,
            'code',
            ShowServiceError.invalidData,
          ),
        ),
      );

      expect(
        await firestore.collection('shows').doc('new-show').get(),
        isNotNull,
      );
      expect(
        (await firestore.collection('shows').doc('new-show').get()).exists,
        isFalse,
      );
    });

    test('creates a show atomically with at least one initial slot', () async {
      final slot = SlotModel.newEmpty(
        id: 'slot-1',
        label: 'Evening',
        startAt: DateTime(2030, 12, 12, 19),
      );

      await service.createShow(show: show, slots: [slot]);

      final savedShow =
          await firestore.collection('shows').doc('new-show').get();
      final savedSlot = await firestore
          .collection('shows/new-show/slots')
          .doc('slot-1')
          .get();

      expect(savedShow.data()?['slotCount'], 1);
      expect(savedSlot.exists, isTrue);
    });
  });

  group('ShowService.watchActiveShows', () {
    test('returns only active shows ordered by newest createdAt first', () async {
      final shows = firestore.collection('shows');

      await shows.doc('old-show').set({
        'title': 'Old Show',
        'description': 'Old description',
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.active,
        'createdAt': DateTime(2026, 12, 1),
      });

      await shows.doc('new-show').set({
        'title': 'New Show',
        'description': 'New description',
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 15),
        'status': ShowStatus.active,
        'createdAt': DateTime(2026, 12, 5),
      });

      await shows.doc('cancelled-show').set({
        'title': 'Cancelled Show',
        'description': 'Cancelled description',
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 19),
        'status': ShowStatus.cancelled,
        'createdAt': DateTime(2026, 12, 6),
      });

      await shows.doc('completed-show').set({
        'title': 'Completed Show',
        'description': 'Completed description',
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 19),
        'status': ShowStatus.completed,
        'createdAt': DateTime(2026, 12, 7),
      });

      final result = await service.watchActiveShows().first;

      expect(result, hasLength(2));
      expect(result.map((show) => show.id), ['new-show', 'old-show']);
      expect(result.every((show) => show.status == ShowStatus.active), isTrue);
    });

    test('does not discover cancelled or completed shows when no active shows exist', () async {
      await firestore.collection('shows').doc('cancelled-show').set({
        'title': 'Cancelled Show',
        'description': '',
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.cancelled,
        'createdAt': DateTime(2026, 12, 1),
      });

      await firestore.collection('shows').doc('completed-show').set({
        'title': 'Completed Show',
        'description': '',
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.completed,
        'createdAt': DateTime(2026, 12, 2),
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
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.active,
      });

      final result = await service.getShow('show-1');

      expect(result, isNotNull);
      expect(result!.id, 'show-1');
      expect(result.title, 'Test Match');
    });

    test('still reads a cancelled show for historical booking details', () async {
      await firestore.collection('shows').doc('cancelled-show').set({
        'title': 'Cancelled Show',
        'description': 'Historical booking',
        'imageBase64': '',
        'showDate': DateTime(2026, 12, 12),
        'status': ShowStatus.cancelled,
      });

      final result = await service.getShow('cancelled-show');

      expect(result, isNotNull);
      expect(result!.status, ShowStatus.cancelled);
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

  group('ShowService robustness and search', () {
    Future<void> addShow(String id, String title, {
      DateTime? createdAt,
      DateTime? showDate,
      String status = ShowStatus.active,
    }) {
      return firestore.collection('shows').doc(id).set({
        'title': title,
        'description': 'd',
        'imageBase64': '',
        'showDate': showDate ?? DateTime(2030, 12, 12),
        'status': status,
        'createdAt': createdAt ?? DateTime(2026, 12, 1),
        'titleLowercase': title.trim().toLowerCase(),
      });
    }

    test('watchActiveShows skips an invalid document', () async {
      await addShow('good', 'Good Show');
      await firestore.collection('shows').doc('broken').set({
        'title': 'Broken',
        'status': ShowStatus.active,
        'createdAt': DateTime(2026, 12, 2),
        // showDate missing -> cannot be parsed
      });

      final result = await service.watchActiveShows().first;

      expect(result.map((s) => s.id), ['good']);
    });

    test('watchSlots skips an invalid slot', () async {
      final slots = firestore.collection('shows/show-1/slots');
      await slots.doc('ok').set({
        'label': 'Ok',
        'startAt': DateTime(2026, 12, 12, 10),
        'totalSeats': 47,
        'bookedSeats': [],
        'totalBooked': 0,
        'status': SlotStatus.available,
      });
      await slots.doc('bad').set({
        'label': 'Bad',
        'startAt': DateTime(2026, 12, 12, 11),
        'totalSeats': 47,
        // Corrupt data: seat numbers must be numbers.
        'bookedSeats': ['x'],
        'totalBooked': 1,
        'status': SlotStatus.available,
      });

      final result = await service.watchSlots('show-1').first;

      expect(result.map((s) => s.id), ['ok']);
    });

    test('searchShows matches title substrings ignoring case and spaces',
        () async {
      await addShow('a', 'Final Match');
      await addShow('b', 'Friendly Game');
      await addShow('c', 'Semi Final');
      await addShow('d', 'Final Old Match', status: ShowStatus.completed);
      await addShow(
        'expired',
        'Final Past Match',
        showDate: DateTime(2020, 12, 12),
      );

      final result = await service.searchShows('  FI ');

      expect(result.map((s) => s.id), ['a', 'c']);
      expect(result.every((show) => show.status == ShowStatus.active), isTrue);
      expect(await service.searchShows('f'), hasLength(3));
      expect(await service.searchShows('zzz'), isEmpty);
      expect(await service.searchShows('   '), isEmpty);
    });
  });
}
