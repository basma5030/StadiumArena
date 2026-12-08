import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  group('ShowModel', () {
    test('creates a show with the expected values', () {
      final date = DateTime(2026, 12, 12);

      final show = ShowModel(
        id: 'show-1',
        title: 'Test Match',
        description: 'Test description',
        imageBase64: '',
        showDate: date,
        status: ShowStatus.active,
      );

      expect(show.id, 'show-1');
      expect(show.title, 'Test Match');
      expect(show.showDate, date);
      expect(show.status, ShowStatus.active);
    });

    test('converts show data to Firestore format', () {
      final date = DateTime(2026, 12, 12);

      final show = ShowModel(
        id: 'show-1',
        title: 'Test Match',
        description: 'Test description',
        imageBase64: '',
        showDate: date,
        status: ShowStatus.active,
        createdAt: date,
        titleLowercase: 'test match',
      );

      final data = show.toFirestore();

      expect(data['title'], 'Test Match');
      expect(data['description'], 'Test description');
      expect(data['showDate'], Timestamp.fromDate(date));
      expect(data['createdAt'], Timestamp.fromDate(date));
      expect(data['titleLowercase'], 'test match');
      expect(data['status'], ShowStatus.active);
    });
  });

  group('SlotModel', () {
    test('calculates available seats correctly', () {
      final slot = SlotModel(
        id: 'slot-1',
        label: 'Evening',
        startAt: DateTime(2026, 12, 12, 19),
        totalSeats: 47,
        bookedSeats: [1, 2, 3, 4, 5],
        totalBooked: 5,
        status: SlotStatus.available,
      );

      expect(slot.availableSeats, 42);
    });

    test('returns zero available seats when the slot is full', () {
      final slot = SlotModel(
        id: 'slot-2',
        label: 'Night',
        startAt: DateTime(2026, 12, 12, 21),
        totalSeats: 47,
        bookedSeats: List.generate(47, (index) => index + 1),
        totalBooked: 47,
        status: SlotStatus.full,
      );

      expect(slot.availableSeats, 0);
    });

    test('converts slot data to Firestore format', () {
      final date = DateTime(2026, 12, 12, 19);

      final slot = SlotModel(
        id: 'slot-1',
        label: 'Evening',
        startAt: date,
        totalSeats: 47,
        bookedSeats: [1, 2],
        totalBooked: 2,
        status: SlotStatus.available,
      );

      final data = slot.toFirestore();

      expect(data['label'], 'Evening');
      expect(data['startAt'], Timestamp.fromDate(date));
      expect(data['totalSeats'], 47);
      expect(data['bookedSeats'], [1, 2]);
      expect(data['totalBooked'], 2);
      expect(data['status'], SlotStatus.available);
    });
  });

  group('UserModel', () {
    test('creates a user with the expected values', () {
      final user = UserModel(
        uid: 'user-1',
        name: 'Test User',
        email: 'test@example.com',
      );

      expect(user.uid, 'user-1');
      expect(user.name, 'Test User');
      expect(user.email, 'test@example.com');
      expect(user.createdAt, isNull);
    });

    test('includes profile fields and server timestamps', () {
      final user = UserModel(
        uid: 'user-1',
        name: 'Test User',
        email: 'test@example.com',
      );

      final data = user.toFirestore();

      expect(data['uid'], 'user-1');
      expect(data['name'], 'Test User');
      expect(data['email'], 'test@example.com');
      expect(data.containsKey('createdAt'), isTrue);
      expect(data.containsKey('updatedAt'), isTrue);
    });
  });
}
