import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Something that can show a "new booking" alert to the vendor.
/// Abstract so tests can replace it.
abstract class BookingNotifier {
  Future<void> init();

  Future<void> showNewBooking({
    required int id,
    required String title,
    required String body,
  });
}

/// Android/iOS local notifications (no FCM, no server).
///
/// Limits (documented in the README): it only fires while the vendor app
/// process is alive (foreground or background). After Force Stop or when the
/// system kills the process, no notification is shown. Guaranteed delivery
/// would need FCM + a trusted server, which is out of scope.
class LocalBookingNotifier implements BookingNotifier {
  LocalBookingNotifier({
    FlutterLocalNotificationsPlugin? plugin,
    this.requestPermission = true,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Ask for the Android 13+ notification permission. Only possible from
  /// the app UI, not from the background service.
  final bool requestPermission;
  bool _ready = false;

  static const String channelId = 'bookings';
  static const String channelName = 'Bookings';
  static const String channelDescription =
      'Alerts when customers book seats in your shows.';

  /// Low-importance channel for the permanent "watching bookings"
  /// notification of the background service.
  static const String watchChannelId = 'booking_watch';
  static const String watchChannelName = 'Booking monitor';

  @override
  Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
      );

      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.high,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          watchChannelId,
          watchChannelName,
          description: 'Shown while the app watches for new bookings.',
          importance: Importance.low,
        ),
      );
      // Android 13+: shows the system permission dialog once.
      if (requestPermission) {
        await android?.requestNotificationsPermission();
      }

      _ready = true;
    } catch (error) {
      // Notifications are a convenience: never crash the app because of them.
      debugPrint('LocalBookingNotifier: init failed: $error');
    }
  }

  @override
  Future<void> showNewBooking({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_ready) await init();
    if (!_ready) return;
    try {
      await _plugin.show(
        id,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (error) {
      debugPrint('LocalBookingNotifier: show failed: $error');
    }
  }

  /// "Bookings summary" shown when the vendor opens the app. Uses a fixed
  /// ID, so opening the app again replaces it instead of stacking.
  Future<void> showSummary({
    required String title,
    required String body,
    List<String> lines = const [],
  }) async {
    if (!_ready) await init();
    if (!_ready) return;
    try {
      await _plugin.show(
        summaryNotificationId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: lines.isEmpty
                ? null
                : InboxStyleInformation(lines, summaryText: body),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (error) {
      debugPrint('LocalBookingNotifier: summary failed: $error');
    }
  }

  static const int summaryNotificationId = 4700;
}
