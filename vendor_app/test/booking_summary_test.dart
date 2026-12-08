import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';
import 'package:vendor_app/notifications/booking_summary.dart';

ShowModel show(String id, String title) => ShowModel(
  id: id,
  title: title,
  description: 'd',
  imageBase64: '',
  showDate: DateTime(2026, 12, 12),
  status: ShowStatus.active,
);

SlotModel slot(String id, String label, List<int> booked) => SlotModel(
  id: id,
  label: label,
  startAt: DateTime(2026, 12, 12, 18),
  totalSeats: 47,
  bookedSeats: booked,
  totalBooked: booked.length,
  status: SlotStatus.available,
);

void main() {
  test('summarizes booked seats per slot', () {
    final summary = BookingSummary.fromData(
      [show('a', 'Derby'), show('b', 'Final')],
      {
        'a': [slot('s1', 'Evening', [1, 2, 3]), slot('s2', 'Night', [])],
        'b': [slot('s3', 'Noon', [9])],
      },
    );

    expect(summary.title, 'Bookings summary');
    expect(summary.body, '4 seats booked in 2 slots.');
    expect(summary.lines, [
      'Derby · Evening: 3/47 booked',
      'Final · Noon: 1/47 booked',
    ]);
  });

  test('says when nothing is booked', () {
    final summary = BookingSummary.fromData(
      [show('a', 'Derby')],
      {'a': [slot('s1', 'Evening', [])]},
    );
    expect(summary.body, 'No seats booked yet in your 1 show.');
    expect(summary.lines, isEmpty);
  });

  test('says when there are no shows', () {
    final summary = BookingSummary.fromData([], {});
    expect(summary.body, 'You have no active shows yet.');
  });
}
