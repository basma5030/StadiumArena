import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'notifications/vendor_notification_service.dart';
import 'Repos/notification_repository.dart';
import 'Cubits/notification/notification_cubit.dart';
import 'routes/app_routes.dart';
import 'screens/camera_capture_screen.dart';
import 'screens/show_details_screen.dart';
import 'screens/show_form_screen.dart';
import 'screens/shows_list_screen.dart';
import 'screens/slot_seats_screen.dart';
import 'screens/vendor_notifications_screen.dart';
import 'services/show_image_service.dart';
import 'state/shows_controller.dart';

final GlobalKey<NavigatorState> vendorNavigatorKey = GlobalKey<NavigatorState>();

Route<dynamic>? _onGenerateVendorRoute(RouteSettings settings) {
  switch (settings.name) {
    case VendorRoutes.showForm:
      final args = settings.arguments;
      if (args is! VendorShowFormRouteArgs) return null;
      return MaterialPageRoute<String>(
        settings: settings,
        builder: (_) => ShowFormScreen(existing: args.existing),
      );
    case VendorRoutes.showDetails:
      final args = settings.arguments;
      if (args is! VendorShowDetailsRouteArgs) return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ShowDetailsScreen(showId: args.showId),
      );
    case VendorRoutes.slotSeats:
      final args = settings.arguments;
      if (args is! VendorSlotSeatsRouteArgs) return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => SlotSeatsScreen(
          showId: args.showId,
          showTitle: args.showTitle,
          slotId: args.slotId,
        ),
      );
    case VendorRoutes.cameraCapture:
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => const CameraCaptureScreen(),
      );
    case VendorRoutes.notifications:
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const VendorNotificationsScreen(),
      );
    default:
      return null;
  }
}

/// FCM notification handling is initialized in main.dart and exposed here
/// so the Vendor UI can render its per-device notification inbox.
class VendorApp extends StatelessWidget {
  const VendorApp({
    super.key,
    required this.showService,
    required this.notificationService,
    this.imageService = const ShowImageService(),
  });

  final ShowService showService;
  final VendorNotificationService notificationService;
  final ShowImageService imageService;

  @override
  Widget build(BuildContext context) {
    final notificationRepository = NotificationRepository(notificationService);
    return MultiProvider(
      providers: [
        Provider<ShowService>.value(value: showService),
        ChangeNotifierProvider<VendorNotificationService>.value(
          value: notificationService,
        ),
        Provider<ShowImageService>.value(value: imageService),
        ChangeNotifierProvider<ShowsController>(
          create: (_) => ShowsController(showService),
        ),
      ],
      child: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<NotificationRepository>.value(value: notificationRepository),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<NotificationCubit>(
              create: (_) => NotificationCubit(notificationRepository)..loadNotifications(),
            ),
          ],
          child: MaterialApp(
        navigatorKey: vendorNavigatorKey,
        debugShowCheckedModeBanner: false,
        title: 'Stadium Arena Vendor',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF842B48),
            surface: Colors.white,
          ),
          useMaterial3: true,
        ),
        onGenerateRoute: _onGenerateVendorRoute,
        home: const ShowsListScreen(),
          ),
        ),
      ),
    );
  }
}
