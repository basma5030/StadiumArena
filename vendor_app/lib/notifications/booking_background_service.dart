import 'dart:async';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../config.dart';
import '../firebase_options.dart';
import 'booking_notifier.dart';
import 'booking_totals_store.dart';
import 'booking_watcher.dart';

/// Keeps [BookingWatcher] running in an Android foreground service, so the
/// vendor gets "New booking" notifications even after closing the app
/// (swiping it away from recent apps).
///
/// Android requires a small permanent notification ("Watching for new
/// bookings…") while the service runs.
///
/// Limits: nothing runs after Force Stop or after the phone restarts until
/// the app is opened again. Bookings missed meanwhile are notified when the
/// app starts (totals are persisted). Guaranteed push with the app fully
/// stopped would need FCM + Cloud Functions (Blaze plan) — out of scope.
class BookingBackgroundService {
  const BookingBackgroundService._();

  static const int _foregroundNotificationId = 4747;

  /// Call once from `main()` after Firebase is initialized.
  static Future<void> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      // iOS does not allow a long-running listener; skip the service there.
      return;
    }

    // Creates the channels and asks for the notification permission (UI).
    await LocalBookingNotifier().init();

    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: bookingServiceOnStart,
        autoStart: true,
        autoStartOnBoot: false,
        isForegroundMode: true,
        notificationChannelId: LocalBookingNotifier.watchChannelId,
        initialNotificationTitle: 'Stadium Vendor',
        initialNotificationContent: 'Watching for new bookings…',
        foregroundServiceNotificationId: _foregroundNotificationId,
        foregroundServiceTypes: [AndroidForegroundType.specialUse],
      ),
      iosConfiguration: IosConfiguration(autoStart: false),
    );

    if (!await service.isRunning()) {
      await service.startService();
    }
  }
}

/// Entry point of the background isolate (must be top-level).
@pragma('vm:entry-point')
Future<void> bookingServiceOnStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  BookingWatcher? watcher;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    configureFirestore();

    watcher = BookingWatcher(
      service: ShowService(),
      notifier: LocalBookingNotifier(requestPermission: false),
      store: await PrefsBookingTotalsStore.open(),
    );
    await watcher.start();
  } catch (error) {
    debugPrint('BookingBackgroundService: failed to start: $error');
  }

  service.on('stop').listen((_) async {
    await watcher?.stop();
    await service.stopSelf();
  });
}
