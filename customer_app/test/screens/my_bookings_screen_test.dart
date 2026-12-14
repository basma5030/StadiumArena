import 'package:customer_app/screens/my_bookings_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  late FakeFirebaseFirestore firestore;

  Future<void> seedBooking({
    required String showStatus,
    required String slotStatus,
    required DateTime slotStart,
  }) async {
    await firestore.collection('shows').doc('show-1').set({
      'title': 'Final Match',
      'description': 'Championship final',
      'imageBase64': '',
      'showDate': DateTime.now(),
      'status': showStatus,
      'titleLowercase': 'final match',
      'createdAt': DateTime.now(),
    });
    await firestore.doc('shows/show-1/slots/slot-1').set({
      'label': 'Evening',
      'startAt': slotStart,
      'totalSeats': 47,
      'bookedSeats': [12],
      'totalBooked': 1,
      'status': slotStatus,
    });
    await firestore.collection('bookings').doc('booking-1').set({
      'userId': 'customer-1',
      'showId': 'show-1',
      'slotId': 'slot-1',
      'seats': [12],
      'seatCount': 1,
      'status': BookingStatus.confirmed,
      'createdAt': DateTime.now(),
      'showTitle': 'Final Match',
      'showDate': DateTime.now(),
      'slotLabel': 'Evening',
      'slotStartAt': slotStart,
    });
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MyBookingsScreen(
          firestore: firestore,
          user: MockUser(uid: 'customer-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    firestore = FakeFirebaseFirestore();
  });

  testWidgets('renders booking details from its snapshot when show and slot are gone', (tester) async {
    await seedBooking(
      showStatus: ShowStatus.active,
      slotStatus: SlotStatus.available,
      slotStart: DateTime.now().add(const Duration(days: 2)),
    );
    await firestore.doc('shows/show-1').delete();
    await firestore.doc('shows/show-1/slots/slot-1').delete();
    await pumpScreen(tester);

    expect(find.text('Final Match'), findsOneWidget);
    expect(find.textContaining('Slot: Evening'), findsOneWidget);
    expect(find.text('Seats: 12'), findsOneWidget);
  });

  testWidgets('shows confirmed status for a future active booking', (tester) async {
    await seedBooking(
      showStatus: ShowStatus.active,
      slotStatus: SlotStatus.available,
      slotStart: DateTime.now().add(const Duration(days: 2)),
    );
    await pumpScreen(tester);

    expect(find.text('Final Match'), findsOneWidget);
    expect(find.textContaining('Slot: Evening'), findsOneWidget);
    expect(find.text('Seats: 12'), findsOneWidget);
    expect(find.text('Status: Confirmed'), findsOneWidget);
  });

  testWidgets('shows cancelled status when the show or slot is cancelled', (tester) async {
    await seedBooking(
      showStatus: ShowStatus.cancelled,
      slotStatus: SlotStatus.cancelled,
      slotStart: DateTime.now().add(const Duration(days: 2)),
    );
    await pumpScreen(tester);

    expect(find.text('Final Match'), findsOneWidget);
    expect(find.text('Status: Cancelled'), findsOneWidget);
  });

  testWidgets('shows completed status when the show is completed', (tester) async {
    await seedBooking(
      showStatus: ShowStatus.completed,
      slotStatus: SlotStatus.available,
      slotStart: DateTime.now().add(const Duration(days: 2)),
    );
    await pumpScreen(tester);

    expect(find.text('Status: Completed'), findsOneWidget);
  });

  testWidgets('shows expired status after the slot start time', (tester) async {
    await seedBooking(
      showStatus: ShowStatus.active,
      slotStatus: SlotStatus.available,
      slotStart: DateTime.now().subtract(const Duration(minutes: 1)),
    );
    await pumpScreen(tester);

    expect(find.text('Status: Expired'), findsOneWidget);
  });
}
