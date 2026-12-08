import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'notifications/vendor_notification_service.dart';
import 'screens/shows_list_screen.dart';
import 'services/show_image_service.dart';
import 'state/shows_controller.dart';

final GlobalKey<NavigatorState> vendorNavigatorKey = GlobalKey<NavigatorState>();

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
      child: MaterialApp(
        navigatorKey: vendorNavigatorKey,
        debugShowCheckedModeBanner: false,
        title: 'Stadium Arena Vendor',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
          useMaterial3: true,
        ),
        home: const ShowsListScreen(),
      ),
    );
  }
}
