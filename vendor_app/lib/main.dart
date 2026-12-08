import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'app.dart';
import 'config.dart';
import 'firebase_options.dart';
import 'notifications/booking_notifier.dart';
import 'notifications/booking_summary.dart';
import 'notifications/vendor_notification_service.dart';
import 'screens/show_details_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Emulator settings: see config.dart.
  configureFirestore();

  FirebaseMessaging.onBackgroundMessage(
    vendorFirebaseMessagingBackgroundHandler,
  );
  final notificationService = VendorNotificationService();
  final notificationInitialization = notificationService
      .initialize(onTap: _openVendorNotification)
      .catchError((Object error) {
        debugPrint('Vendor push notifications unavailable: $error');
      });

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
      unawaited(notificationService.refresh());
      final away = leftAt == null ? null : DateTime.now().difference(leftAt!);
      leftAt = null;
      if (away != null && away > const Duration(seconds: 30)) {
        _showBookingSummary(showService);
      }
    },
  );

  // No vendor login: the app opens directly on the shows list.
  runApp(VendorApp(
    showService: showService,
    notificationService: notificationService,
  ));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await notificationInitialization;
    await notificationService.handleInitialMessage();
  });
}

void _openVendorNotification(Map<String, dynamic> data) {
  final showId = data['showId']?.toString() ?? '';
  final navigator = vendorNavigatorKey.currentState;
  if (showId.isEmpty || navigator == null) return;
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => ShowDetailsScreen(showId: showId),
    ),
  );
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
