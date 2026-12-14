import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'package:customer_app/booking/booking_screen.dart';
import 'package:customer_app/services/auth_service.dart';
import 'package:customer_app/main.dart' show onGenerateCustomerRoute;
import 'package:customer_app/screens/show_details_screen.dart';
import 'package:customer_app/screens/shows_list_screen.dart';
import 'package:customer_app/screens/customer_notifications_screen.dart';
import 'package:customer_app/Cubits/notification/notification_cubit.dart';
import 'package:customer_app/Repos/notification_repository.dart';

Future<void> _seedMockShows(FakeFirebaseFirestore firestore) async {
  final shows = firestore.collection(FirestoreCollections.shows);

  await shows.doc('demo-show-1').set({
    'title': 'Champions Cup Final',
    'description': 'Final match under the stadium lights.',
    'imageBase64': '',
    'showDate': DateTime(2030, 12, 12),
    'status': ShowStatus.active,
    'titleLowercase': 'champions cup final',
    'createdAt': DateTime(2026, 12, 5),
  });

  await shows
      .doc('demo-show-1')
      .collection(FirestoreCollections.slots)
      .doc('slot-1')
      .set({
        'label': '4:00 PM',
        'startAt': DateTime(2030, 12, 12, 16, 0),
        'totalSeats': StadiumLimits.totalSeats,
        'bookedSeats': [1, 2],
        'totalBooked': 2,
        'status': SlotStatus.available,
      });

  await shows
      .doc('demo-show-1')
      .collection(FirestoreCollections.slots)
      .doc('slot-2')
      .set({
        'label': '7:00 PM',
        'startAt': DateTime(2030, 12, 12, 19, 0),
        'totalSeats': StadiumLimits.totalSeats,
        'bookedSeats': List<int>.generate(47, (i) => i + 1),
        'totalBooked': 47,
        'status': SlotStatus.full,
      });

  await shows
      .doc('demo-show-1')
      .collection(FirestoreCollections.slots)
      .doc('slot-3')
      .set({
        'label': '9:00 PM',
        'startAt': DateTime(2030, 12, 12, 21, 0),
        'totalSeats': StadiumLimits.totalSeats,
        'bookedSeats': <int>[],
        'totalBooked': 0,
        'status': SlotStatus.cancelled,
      });

  await shows.doc('demo-show-2').set({
    'title': 'City Derby Night',
    'description': 'Local rivals clash at Stadium Arena.',
    'imageBase64': '',
    'showDate': DateTime(2030, 12, 15),
    'status': ShowStatus.active,
    'titleLowercase': 'city derby night',
    'createdAt': DateTime(2026, 12, 4),
  });

  await shows.doc('cancelled-show').set({
    'title': 'Cancelled Friendly',
    'description': 'Should not be shown to customers.',
    'imageBase64': '',
    'showDate': DateTime(2030, 12, 20),
    'status': ShowStatus.cancelled,
    'titleLowercase': 'cancelled friendly',
    'createdAt': DateTime(2026, 12, 6),
  });
}

void main() {
  testWidgets('booking requires a registered customer account', (
    tester,
  ) async {
    final auth = MockFirebaseAuth(signedIn: false);
    await tester.pumpWidget(
      MaterialApp(
        home: BookingScreen(
          showId: 'show-1',
          slotId: 'slot-1',
          auth: auth,
          authService: AuthService(
            auth: auth,
            firestore: FakeFirebaseFirestore(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Please sign in or create a customer account before booking seats.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Continue as guest'), findsNothing);
  });

  late FakeFirebaseFirestore firestore;
  late ShowService showService;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    showService = ShowService(firestore: firestore);
  });

  testWidgets('ShowsListScreen shows empty message when no active shows exist', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
          onGenerateRoute: onGenerateCustomerRoute,
          home: ShowsListScreen(showService: showService),
        ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No shows available'), findsOneWidget);
  });

  testWidgets(
    'ShowsListScreen displays supported shows, filters search, and opens details',
    (tester) async {
      await _seedMockShows(firestore);

      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: onGenerateCustomerRoute,
          home: ShowsListScreen(showService: showService),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Champions Cup Final'), findsOneWidget);
      // Cancelled shows stay readable in booking history, not customer discovery.
      expect(find.text('Cancelled Friendly'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('City Derby Night'),
        300,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('City Derby Night'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'derby');
      await tester.pump();

      expect(find.text('City Derby Night'), findsOneWidget);
      expect(find.text('Champions Cup Final'), findsNothing);

      await tester.enterText(find.byType(TextField), 'unknown match');
      await tester.pump();

      expect(find.text('No shows match your search'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.clear));
      await tester.pump();

      expect(find.text('Champions Cup Final'), findsOneWidget);

      await tester.ensureVisible(find.text('Champions Cup Final'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Champions Cup Final'));
      await tester.pumpAndSettle();

      expect(find.text('Show Details'), findsOneWidget);
      expect(find.text('Available Time Slots'), findsOneWidget);
    },
  );

  testWidgets(
    'ShowDetailsScreen displays slots and triggers onSlotSelected only for available slots',
    (tester) async {
      await _seedMockShows(firestore);

      ShowModel? selectedShow;
      SlotModel? selectedSlot;

      await tester.pumpWidget(
        MaterialApp(
          home: ShowDetailsScreen(
            showId: 'demo-show-1',
            showService: showService,
            onSlotSelected: (show, slot) {
              selectedShow = show;
              selectedSlot = slot;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Champions Cup Final'), findsOneWidget);
      expect(find.text('4:00 PM'), findsOneWidget);
      expect(find.text('Available Seats: 45'), findsOneWidget);
      expect(find.text('Available'), findsOneWidget);

      await tester.ensureVisible(find.text('7:00 PM'));
      await tester.pumpAndSettle();
      expect(find.text('Full'), findsOneWidget);
      await tester.tap(find.text('7:00 PM'));
      await tester.pump();
      expect(selectedSlot, isNull);

      await tester.ensureVisible(find.text('9:00 PM'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled'), findsOneWidget);
      await tester.tap(find.text('9:00 PM'));
      await tester.pump();
      expect(selectedSlot, isNull);

      await tester.ensureVisible(find.text('4:00 PM'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4:00 PM'));
      await tester.pump();

      expect(selectedShow?.id, 'demo-show-1');
      expect(selectedSlot?.id, 'slot-1');
    },
  );

  testWidgets('selecting an available slot opens the real booking screen', (
    tester,
  ) async {
    await _seedMockShows(firestore);

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: onGenerateCustomerRoute,
        home: ShowsListScreen(
          showService: showService,
          bookingService: BookingService(firestore: firestore),
          userId: 'customer-1',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Champions Cup Final'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Champions Cup Final'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('4:00 PM'));
    await tester.tap(find.text('4:00 PM'));
    await tester.pumpAndSettle();

    expect(find.byType(BookingScreen), findsOneWidget);
    expect(find.text('Champions Cup Final · 4:00 PM'), findsOneWidget);
    expect(find.text('45 of 47 seats available'), findsOneWidget);
  });

  testWidgets(
    'opening a customer notification marks it read and opens its payload',
    (tester) async {
      await firestore
          .collection('users')
          .doc('customer-1')
          .collection('notifications')
          .doc('show-update-1')
          .set({
            'title': 'Show updated',
            'body': 'The show details have changed.',
            'type': 'show_updated',
            'showId': 'demo-show-1',
            'route': 'show_details',
            'isRead': false,
            'createdAt': DateTime(2026, 12, 8),
          });

      Map<String, dynamic>? openedNotification;
      await tester.pumpWidget(
        BlocProvider(
          create: (_) => NotificationCubit(
            NotificationRepository(firestore: firestore),
            foregroundMessages: const Stream.empty(),
          ),
          child: MaterialApp(
            home: CustomerNotificationsScreen(
              userId: 'customer-1',
              onOpen: (data) => openedNotification = data,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Show updated'), findsOneWidget);
      await tester.tap(find.text('Show updated'));
      await tester.pumpAndSettle();

      final savedNotification = await firestore
          .collection('users')
          .doc('customer-1')
          .collection('notifications')
          .doc('show-update-1')
          .get();

      expect(savedNotification.data()?['isRead'], isTrue);
      expect(openedNotification?['showId'], 'demo-show-1');
      expect(openedNotification?['route'], 'show_details');
    },
  );



  testWidgets('hides shows whose calendar date has passed from customer discovery', (tester) async {
    final pastDate = DateTime.now().subtract(const Duration(days: 1));
    await firestore.collection('shows').doc('expired-show').set({
      'title': 'Expired Show',
      'description': 'This show has ended.',
      'imageBase64': '',
      'showDate': DateTime(pastDate.year, pastDate.month, pastDate.day),
      'status': ShowStatus.active,
      'titleLowercase': 'expired show',
      'createdAt': DateTime.now(),
    });

    await tester.pumpWidget(
      MaterialApp(home: ShowsListScreen(showService: showService)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Expired Show'), findsNothing);
    expect(find.text('No shows match your search'), findsOneWidget);
  });

  testWidgets('hides slots whose start time has passed', (tester) async {
    final now = DateTime.now();
    final showDate = DateTime(now.year, now.month, now.day);
    await firestore.collection('shows').doc('today-show').set({
      'title': 'Today Show',
      'description': 'A show today.',
      'imageBase64': '',
      'showDate': showDate,
      'status': ShowStatus.active,
      'titleLowercase': 'today show',
      'createdAt': now,
    });
    await firestore.doc('shows/today-show/slots/slot-1').set({
      'label': 'Already started',
      'startAt': now.subtract(const Duration(minutes: 1)),
      'totalSeats': StadiumLimits.totalSeats,
      'bookedSeats': <int>[],
      'totalBooked': 0,
      'status': SlotStatus.available,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: ShowDetailsScreen(
          showId: 'today-show',
          showService: showService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today Show'), findsOneWidget);
    expect(find.text('Already started'), findsNothing);
    expect(find.text('No upcoming time slots available'), findsOneWidget);
  });

  testWidgets('does not show details for a show from a past date', (
    tester,
  ) async {
    final pastDate = DateTime.now().subtract(const Duration(days: 1));
    await firestore.collection('shows').doc('past-detail-show').set({
      'title': 'Past Detail Show',
      'description': 'This show has ended.',
      'imageBase64': '',
      'showDate': DateTime(pastDate.year, pastDate.month, pastDate.day),
      'status': ShowStatus.active,
      'titleLowercase': 'past detail show',
      'createdAt': DateTime.now(),
    });

    await tester.pumpWidget(
      MaterialApp(
        home: ShowDetailsScreen(
          showId: 'past-detail-show',
          showService: showService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('This show has ended.'), findsOneWidget);
    expect(find.text('Available Time Slots'), findsNothing);
  });
}
