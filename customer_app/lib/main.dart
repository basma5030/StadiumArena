import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'booking/booking_screen.dart';
import 'routes/app_routes.dart';
import 'screens/customer_notification_details_screen.dart';
import 'screens/customer_notifications_screen.dart';
import 'screens/show_details_screen.dart';
import 'screens/my_bookings_screen.dart';
import 'screens/shows_list_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/sign_up_screen.dart';
import 'services/customer_notification_service.dart';
import 'Repos/notification_repository.dart';
import 'Cubits/notification/notification_cubit.dart';
import 'services/auth_service.dart';
import 'services/mock_show_service.dart';

/// Mock data is opt-in for local UI previews. Normal app launches use Firestore.
const bool _useMockData = bool.fromEnvironment(
  'USE_MOCK_DATA',
  defaultValue: false,
);

/// Firebase emulators are opt-in so normal builds continue using the project.
const bool _useFirebaseEmulators = bool.fromEnvironment(
  'USE_FIREBASE_EMULATORS',
  defaultValue: false,
);

/// Android emulators reach the host machine through 10.0.2.2.
/// Override this for a physical device using your computer's LAN IP.
const String _firebaseEmulatorHost = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);

/// Enable FCM client registration/listeners. Actual server-side delivery is
/// handled by the separately hosted OAuth notification worker (not Functions).
const bool _enableFcmPush = bool.fromEnvironment(
  'ENABLE_FCM_PUSH',
  defaultValue: true,
);

final GlobalKey<NavigatorState> customerNavigatorKey =
    GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (_useFirebaseEmulators) {
    await FirebaseAuth.instance.useAuthEmulator(_firebaseEmulatorHost, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(
      _firebaseEmulatorHost,
      8085,
    );
  }

  final notificationService = CustomerNotificationService();
  Future<void> notificationInitialization = Future<void>.value();
  if (_enableFcmPush) {
    FirebaseMessaging.onBackgroundMessage(
      customerFirebaseMessagingBackgroundHandler,
    );
    notificationInitialization = notificationService
        .initialize(onTap: _openCustomerNotification)
        .catchError((Object error) {
          debugPrint('Customer push notifications unavailable: $error');
        });
  }

  runApp(MyApp(notificationService: notificationService));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await notificationInitialization;
    if (_enableFcmPush) {
      await notificationService.handleInitialMessage();
    }
  });
}

Route<dynamic>? onGenerateCustomerRoute(RouteSettings settings) {
  switch (settings.name) {
    case CustomerRoutes.signIn:
      final args = settings.arguments;
      if (args is! CustomerAuthRouteArgs) return null;
      return MaterialPageRoute<bool>(
        settings: settings,
        builder: (_) => SignInScreen(authService: args.authService),
      );
    case CustomerRoutes.signUp:
      final args = settings.arguments;
      if (args is! CustomerAuthRouteArgs) return null;
      return MaterialPageRoute<bool>(
        settings: settings,
        builder: (_) => SignUpScreen(authService: args.authService),
      );
    case CustomerRoutes.showDetails:
      final args = settings.arguments;
      if (args is! CustomerShowDetailsRouteArgs) return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ShowDetailsScreen(
          showId: args.showId,
          showService: args.showService,
          onSlotSelected: args.onSlotSelected,
        ),
      );
    case CustomerRoutes.booking:
      final args = settings.arguments;
      if (args is! CustomerBookingRouteArgs) return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => BookingScreen(
          showId: args.showId,
          slotId: args.slotId,
          showTitle: args.showTitle,
          slotLabel: args.slotLabel,
          userId: args.userId,
          bookingService: args.bookingService,
          auth: args.auth,
          authService: args.authService,
        ),
      );
    case CustomerRoutes.myBookings:
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const MyBookingsScreen(),
      );
    case CustomerRoutes.notifications:
      final args = settings.arguments;
      if (args is! CustomerNotificationsRouteArgs) return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => CustomerNotificationsScreen(
          userId: args.userId,
          onOpen: args.onOpen,
        ),
      );
    case CustomerRoutes.notificationDetails:
      final args = settings.arguments;
      if (args is! CustomerNotificationDetailsRouteArgs) return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => CustomerNotificationDetailsScreen(
          title: args.title,
          body: args.body,
        ),
      );
    default:
      return null;
  }
}

Future<void> _markCustomerNotificationRead(
  Map<String, dynamic> data,
) async {
  final notificationId = data['notificationId']?.toString() ?? '';
  if (notificationId.isEmpty) return;

  try {
    // On a cold start, Firebase may still be restoring the signed-in user
    // when the notification tap callback runs. Wait briefly for that state
    // instead of silently leaving the inbox item unread.
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ??
        await auth.authStateChanges().first.timeout(
          const Duration(seconds: 5),
        );
    if (user == null) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('notifications')
        .doc(notificationId)
        .update({'isRead': true});
  } catch (error) {
    debugPrint('Could not mark customer notification as read: $error');
  }
}

void _openCustomerNotification(Map<String, dynamic> data) {
  unawaited(_markCustomerNotificationRead(data));
  final navigator = customerNavigatorKey.currentState;
  if (navigator == null) return;
  final route = data['route']?.toString() ?? '';
  final showId = data['showId']?.toString() ?? '';
  if (route == 'show_details' && showId.isNotEmpty) {
    navigator.pushNamed<void>(
      CustomerRoutes.showDetails,
      arguments: CustomerShowDetailsRouteArgs(showId: showId),
    );
    return;
  }
  navigator.pushNamed<void>(
    CustomerRoutes.notificationDetails,
    arguments: CustomerNotificationDetailsRouteArgs(
      title: data['title']?.toString() ?? 'Stadium Arena',
      body: data['body']?.toString() ?? 'You have a show update.',
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.notificationService});

  final CustomerNotificationService notificationService;

  @override
  Widget build(BuildContext context) {
    final repository = NotificationRepository();
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<NotificationRepository>.value(value: repository),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<NotificationCubit>(
            create: (_) => NotificationCubit(repository),
          ),
        ],
        child: MaterialApp(
      navigatorKey: customerNavigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Stadium Arena',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF842B48),
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: Colors.white,
      ),
      onGenerateRoute: onGenerateCustomerRoute,
      home: ShowsListScreen(
        authService: AuthService(),
        showService: _useMockData ? MockShowService() : null,
        enableBooking: !_useMockData,
        notificationService: _enableFcmPush ? notificationService : null,
      ),
        ),
      ),
    );
  }
}
