import 'package:customer_app/booking/booking_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late BookingService service;

  Future<void> seed({List<int> booked = const []}) async {
    await firestore.collection('shows').doc('show-1').set({
      'title': 'Match',
      'description': 'd',
      'imageBase64': '',
      'showDate': DateTime(2030, 12, 12),
      'status': ShowStatus.active,
      'createdAt': DateTime(2026, 12, 1),
      'titleLowercase': 'match',
      'slotCount': 1,
    });
    await firestore.doc('shows/show-1/slots/slot-1').set({
      'label': 'Evening',
      'startAt': DateTime(2030, 12, 12, 18),
      'totalSeats': 47,
      'bookedSeats': booked,
      'totalBooked': booked.length,
      'status': SlotStatus.available,
    });
  }

  Future<void> pumpScreen(WidgetTester tester, {String userId = 'alice'}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BookingScreen(
          showId: 'show-1',
          slotId: 'slot-1',
          userId: userId,
          bookingService: service,
          firestore: firestore,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = BookingService(firestore: firestore);
  });

  testWidgets('confirm is disabled until a seat is selected', (tester) async {
    await seed(booked: [1]);
    await pumpScreen(tester);

    expect(find.text('46 of 47 seats available'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Confirm booking');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);

    await tester.tap(find.text('5'));
    await tester.pump();

    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    expect(find.text('1 selected: 5'), findsOneWidget);
  });

  testWidgets('books selected seats and updates the grid', (tester) async {
    await seed();
    await pumpScreen(tester);

    await tester.tap(find.text('5'));
    await tester.tap(find.text('6'));
    await tester.pump();
    await tester.tap(find.text('Confirm booking'));
    await tester.pumpAndSettle();

    expect(find.text('Booking confirmed'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final slot = SlotModel.fromFirestore(
      await firestore.doc('shows/show-1/slots/slot-1').get(),
    );
    expect(slot.bookedSeats, [5, 6]);
    expect(find.text('45 of 47 seats available'), findsOneWidget);
    expect(find.text('No seats selected'), findsOneWidget);
  });

  testWidgets('a seat booked by someone else is removed from the selection', (
    tester,
  ) async {
    await seed();
    await pumpScreen(tester);

    await tester.tap(find.text('9'));
    await tester.pump();
    expect(find.text('1 selected: 9'), findsOneWidget);

    // Another customer books seat 9.
    await service.bookSeats(
      showId: 'show-1',
      slotId: 'slot-1',
      userId: 'bob',
      seats: [9],
    );
    await tester.pumpAndSettle();

    expect(find.text('No seats selected'), findsOneWidget);
    expect(find.textContaining('Seat 9 was just booked'), findsOneWidget);
    expect(
      tester.widget<Material>(find.byKey(const ValueKey('seat-9'))).color,
      SeatGrid.bookedColor,
    );
  });

  testWidgets('only confirmed bookings are highlighted as the customer own seats', (tester) async {
    await seed(booked: [4, 5]);
    await firestore.collection('bookings').doc('confirmed-booking').set({
      'userId': 'alice',
      'showId': 'show-1',
      'slotId': 'slot-1',
      'seats': [4],
      'seatCount': 1,
      'status': BookingStatus.confirmed,
    });
    await firestore.collection('bookings').doc('non-confirmed-booking').set({
      'userId': 'alice',
      'showId': 'show-1',
      'slotId': 'slot-1',
      'seats': [5],
      'seatCount': 1,
      'status': 'cancelled',
    });
    await pumpScreen(tester);

    expect(
      tester.widget<Material>(find.byKey(const ValueKey('seat-4'))).color,
      SeatGrid.ownBookedColor,
    );
    expect(
      tester.widget<Material>(find.byKey(const ValueKey('seat-5'))).color,
      SeatGrid.bookedColor,
    );
  });
}