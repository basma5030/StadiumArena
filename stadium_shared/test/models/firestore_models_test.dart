import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    firestore = FakeFirebaseFirestore();
  });

  group('ShowModel.fromFirestore', () {
    test('reads show fields correctly', () async {
      final date = DateTime(2026, 12, 12);
      final ref = firestore.collection('shows').doc('show-1');

      await ref.set({
        'title': 'Test Match',
        'description': 'Test description',
        'imageBase64': '',
        'showDate': Timestamp.fromDate(date),
        'status': ShowStatus.active,
        'createdAt': Timestamp.fromDate(date),
        'titleLowercase': 'test match',
      });

      final snapshot = await ref.get();
      final show = ShowModel.fromFirestore(snapshot);

      expect(show.id, 'show-1');
      expect(show.title, 'Test Match');
      expect(show.description, 'Test description');
      expect(show.showDate, date);
      expect(show.status, ShowStatus.active);
      expect(show.createdAt, date);
      expect(show.titleLowercase, 'test match');
    });

    test('throws when show document has no data', () {
      final snapshot = firestore.collection('shows').doc('missing').snapshots();

      expect(() async {
        await for (final document in snapshot) {
          ShowModel.fromFirestore(document);
          break;
        }
      }, throwsStateError);
    });
  });

  group('SlotModel.fromFirestore', () {
    test('reads slot fields and booked seats correctly', () async {
      final date = DateTime(2026, 12, 12, 19);
      final ref = firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots')
          .doc('slot-1');

      await ref.set({
        'label': 'Evening',
        'startAt': Timestamp.fromDate(date),
        'totalSeats': 47,
        'bookedSeats': [1, 2, 3],
        'totalBooked': 3,
        'status': SlotStatus.available,
      });

      final snapshot = await ref.get();
      final slot = SlotModel.fromFirestore(snapshot);

      expect(slot.id, 'slot-1');
      expect(slot.label, 'Evening');
      expect(slot.startAt, date);
      expect(slot.totalSeats, 47);
      expect(slot.bookedSeats, [1, 2, 3]);
      expect(slot.totalBooked, 3);
      expect(slot.availableSeats, 44);
    });

    test('uses defaults for optional slot fields', () async {
      final ref = firestore
          .collection('shows')
          .doc('show-1')
          .collection('slots')
          .doc('slot-2');

      await ref.set({
        'label': 'Morning',
        'startAt': Timestamp.fromDate(DateTime(2026, 12, 12)),
      });

      final snapshot = await ref.get();
      final slot = SlotModel.fromFirestore(snapshot);

      expect(slot.totalSeats, 47);
      expect(slot.bookedSeats, isEmpty);
      expect(slot.totalBooked, 0);
      expect(slot.status, isEmpty);
    });
  });

  group('UserModel.fromFirestore', () {
    test('reads user profile correctly', () async {
      final date = DateTime(2026, 12, 5);
      final updatedDate = DateTime(2026, 12, 6);
      final ref = firestore.collection('users').doc('user-1');

      await ref.set({
        'uid': 'user-1',
        'name': 'Test User',
        'email': 'test@example.com',
        'createdAt': Timestamp.fromDate(date),
        'updatedAt': Timestamp.fromDate(updatedDate),
      });

      final snapshot = await ref.get();
      final user = UserModel.fromFirestore(snapshot);

      expect(user.uid, 'user-1');
      expect(user.name, 'Test User');
      expect(user.email, 'test@example.com');
      expect(user.createdAt, date);
      expect(user.updatedAt, updatedDate);
    });

    test('uses document ID when uid is missing', () async {
      final ref = firestore.collection('users').doc('user-2');

      await ref.set({'name': 'Another User', 'email': 'another@example.com'});

      final snapshot = await ref.get();
      final user = UserModel.fromFirestore(snapshot);

      expect(user.uid, 'user-2');
      expect(user.createdAt, isNull);
      expect(user.updatedAt, isNull);
    });
  });
}
