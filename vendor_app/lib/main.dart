import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'app.dart';
import 'config.dart';
import 'firebase_options.dart';
import 'notifications/booking_background_service.dart';
import 'notifications/booking_notifier.dart';
import 'notifications/booking_summary.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Emulator settings: see config.dart.
  configureFirestore();

  // Real-time booking notifications, also while the app is closed
  // (Android foreground service). Never block the UI on it.
  BookingBackgroundService.start().catchError(
    (Object error) => debugPrint('Booking notifications not started: $error'),
  );

  final showService = ShowService();

  // Every time the vendor opens the app: one "Bookings summary"
  // notification with the booked seats per slot.
  _showBookingSummary(showService);

  // Also when the vendor comes back to the app after leaving it for a while
  // (not for short trips such as picking an image from the gallery).
  DateTime? leftAt;
  _lifecycleListener = AppLifecycleListener(
    onHide: () => leftAt = DateTime.now(),
    onShow: () {
      final away = leftAt == null ? null : DateTime.now().difference(leftAt!);
      leftAt = null;
      if (away != null && away > const Duration(seconds: 30)) {
        _showBookingSummary(showService);
      }
    },
  );

  // No vendor login: the app opens directly on the shows list.
  runApp(VendorApp(showService: showService));
}

// Kept in a global so it lives as long as the app.
// ignore: unused_element
AppLifecycleListener? _lifecycleListener;

Future<void> _showBookingSummary(ShowService showService) async {
  try {
    final summary = await BookingSummary.load(
      showService,
    ).timeout(const Duration(seconds: 15));
    // The permission is requested by the background service setup.
    final notifier = LocalBookingNotifier(requestPermission: false);
    await notifier.init();
    await notifier.showSummary(
      title: summary.title,
      body: summary.body,
      lines: summary.lines,
    );
  } catch (error) {
    debugPrint('Booking summary not shown: $error');
  }
}
