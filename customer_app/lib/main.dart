import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'booking/booking_screen.dart';
import 'routes/app_routes.dart';
import 'screens/show_details_screen.dart';
import 'screens/my_bookings_screen.dart';
import 'screens/shows_list_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/sign_up_screen.dart';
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

  runApp(const MyApp());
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
    default:
      return null;
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
      ),
    );
  }
}
