import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'app.dart';
import 'config.dart';
import 'firebase_options.dart';
import 'notifications/booking_notifier.dart';
import 'notifications/booking_background_service.dart';
import 'notifications/booking_summary.dart';
import 'notifications/vendor_notification_service.dart';
import 'routes/app_routes.dart';

/// Enable FCM topic subscription and message listeners. Server-side delivery
/// is provided by the separately hosted OAuth notification worker.
const bool _enableFcmPush = bool.fromEnvironment(
  'ENABLE_FCM_PUSH',
  defaultValue: true,
);

/// Optional diagnostic summary; disabled by default to avoid a surprise
/// notification every time the Vendor opens or resumes the app.
const bool _showBookingSummaryOnOpen = bool.fromEnvironment(
  'SHOW_BOOKING_SUMMARY_ON_OPEN',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Emulator settings: see config.dart.
  configureFirestore();

  // The external OAuth backend is the primary booking sender. Keep this local
  // watcher opt-in only to avoid duplicate alerts. The Local Inbox remains
  // enabled for notifications received from FCM.
  const enableLocalBookingWatcher = bool.fromEnvironment(
    'ENABLE_LOCAL_BOOKING_WATCHER',
    defaultValue: false,
  );
  if (enableLocalBookingWatcher) {
    try {
      await BookingBackgroundService.start();
    } catch (error) {
      // Booking monitoring is best-effort and must not block app startup.
      debugPrint('Local booking watcher unavailable: $error');
    }
  }

  final notificationService = VendorNotificationService();
  await notificationService.loadSavedInbox();
  Future<void> notificationInitialization = Future<void>.value();
  if (_enableFcmPush) {
    FirebaseMessaging.onBackgroundMessage(
      vendorFirebaseMessagingBackgroundHandler,
    );
    notificationInitialization = notificationService
        .initialize(onTap: _openVendorNotification)
        .catchError((Object error) {
          debugPrint('Vendor push notifications unavailable: $error');
        });
  }

  final showService = ShowService();

  if (_showBookingSummaryOnOpen) {
    _showBookingSummary(showService);
  }

  // Also when the vendor comes back after being away for more than 30 seconds.
  DateTime? leftAt;
  _lifecycleListener = AppLifecycleListener(
    onHide: () => leftAt = DateTime.now(),
    onShow: () {
      if (_enableFcmPush) unawaited(notificationService.refresh());
      final away = leftAt == null ? null : DateTime.now().difference(leftAt!);
      leftAt = null;
      if (_showBookingSummaryOnOpen &&
          away != null &&
          away > const Duration(seconds: 30)) {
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
    if (_enableFcmPush) {
      await notificationService.handleInitialMessage();
    }
  });
}

void _openVendorNotification(Map<String, dynamic> data) {
  final showId = data['showId']?.toString() ?? '';
  final navigator = vendorNavigatorKey.currentState;
  if (navigator == null) return;

  // Registration notifications have no showId; return to the Vendor home.
  if (data['route']?.toString() == 'vendor_home' || showId.isEmpty) {
    navigator.popUntil((route) => route.isFirst);
    return;
  }

  final slotId = data['slotId']?.toString() ?? '';
  if (slotId.isNotEmpty) {
    navigator.pushNamed<void>(
      VendorRoutes.slotSeats,
      arguments: VendorSlotSeatsRouteArgs(
        showId: showId,
        showTitle: data['showTitle']?.toString() ?? 'Show seats',
        slotId: slotId,
      ),
    );
    return;
  }
  navigator.pushNamed<void>(
    VendorRoutes.showDetails,
    arguments: VendorShowDetailsRouteArgs(showId: showId),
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

    // An empty summary is not a notification-worthy event.
    if (summary.lines.isEmpty) return;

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
