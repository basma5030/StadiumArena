import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'screens/shows_list_screen.dart';
import 'services/show_image_service.dart';
import 'state/shows_controller.dart';

/// Booking notifications are NOT handled here: they run in the background
/// service (see notifications/booking_background_service.dart), so they
/// keep working when this UI is closed.
class VendorApp extends StatelessWidget {
  const VendorApp({
    super.key,
    required this.showService,
    this.imageService = const ShowImageService(),
  });

  final ShowService showService;
  final ShowImageService imageService;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ShowService>.value(value: showService),
        Provider<ShowImageService>.value(value: imageService),
        ChangeNotifierProvider<ShowsController>(
          create: (_) => ShowsController(showService),
        ),
      ],
      child: MaterialApp(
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
