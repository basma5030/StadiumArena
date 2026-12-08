import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  group('BookingModel', () {
    test('round-trips through Firestore', () async {
      final firestore = FakeFirebaseFirestore();
      const model = BookingModel(
        id: 'b1',
        userId: 'alice',
        showId: 'show-1',
        slotId: 'slot-1',
        seats: [2, 5],
        seatCount: 2,
        status: BookingStatus.confirmed,
      );

      await firestore.collection('bookings').doc('b1').set(model.toFirestore());
      final read = BookingModel.fromFirestore(
        await firestore.collection('bookings').doc('b1').get(),
      );

      expect(read.id, 'b1');
      expect(read.userId, 'alice');
      expect(read.seats, [2, 5]);
      expect(read.seatCount, 2);
      expect(read.status, BookingStatus.confirmed);
      expect(read.isValid, isTrue);
    });

    test('validateSeats sorts valid seats', () {
      expect(BookingModel.validateSeats([9, 1, 47]), [1, 9, 47]);
    });

    test('validateSeats rejects empty, duplicates and out of range', () {
      expect(() => BookingModel.validateSeats([]), throwsArgumentError);
      expect(() => BookingModel.validateSeats([1, 1]), throwsArgumentError);
      expect(() => BookingModel.validateSeats([0]), throwsArgumentError);
      expect(() => BookingModel.validateSeats([48]), throwsArgumentError);
    });

    test('isValid is false when seatCount does not match', () {
      const model = BookingModel(
        id: 'b1',
        userId: 'alice',
        showId: 's',
        slotId: 't',
        seats: [1, 2],
        seatCount: 3,
        status: BookingStatus.confirmed,
      );
      expect(model.isValid, isFalse);
    });
  });
}
