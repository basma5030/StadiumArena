import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists booking alerts on the single trusted Vendor installation. No
/// Vendor account or login is required; the backend targets this phone directly
/// using its provisioned FCM registration token.
class VendorNotificationService extends ChangeNotifier {
  VendorNotificationService({
    FirebaseMessaging? messaging,
    FirebaseFirestore? firestore,
    FlutterLocalNotificationsPlugin? localNotifications,
  }) : _messagingOverride = messaging,
       _firestoreOverride = firestore,
       _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String _storageKey = 'vendor_notifications_v1';
  static const String channelId = 'stadium_alerts';
  static const String channelName = 'Stadium Arena alerts';

  final FirebaseMessaging? _messagingOverride;
  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications;
  final List<VendorNotification> _items = [];
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  ValueChanged<Map<String, dynamic>>? onNotificationTap;
  Map<String, dynamic>? _pendingLocalTap;
  bool _initialized = false;

  List<VendorNotification> get items => List.unmodifiable(_items);
  int get unreadCount => _items.where((item) => !item.isRead).length;

  /// Persists a booking detected by the local [BookingWatcher] in this
  /// installation's inbox, even when FCM is unavailable (for example on Spark).
  static Future<void> recordLocalBooking({
    required String showId,
    required String showTitle,
    required String slotId,
    required String slotLabel,
    required int addedSeats,
    required int totalBooked,
    required int totalSeats,
  }) async {
    final item = VendorNotification(
      id: 'local-booking:$showId:$slotId:$totalBooked',
      title: 'New booking: $showTitle',
      body: '$slotLabel: $addedSeats new seat${addedSeats == 1 ? '' : 's'} booked. '
          'Total booked $totalBooked/$totalSeats.',
      data: {
        'type': 'booking_created',
        'showId': showId,
        'showTitle': showTitle,
        'slotId': slotId,
      },
      receivedAt: DateTime.now(),
      isRead: false,
    );
    await _persistItem(item);
  }

  static Future<void> _persistItem(VendorNotification item) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(_storageKey);
    final items = <VendorNotification>[];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          items.addAll(
            decoded.whereType<Map>().map(
              (value) => VendorNotification.fromJson(
                Map<String, dynamic>.from(value),
              ),
            ),
          );
        }
      } catch (error) {
        debugPrint('Could not read vendor notification history: $error');
      }
    }
    final existing = items.indexWhere((value) => value.id == item.id);
    if (existing >= 0) {
      items[existing] = item.copyWith(isRead: items[existing].isRead);
    } else {
      items.insert(0, item);
    }
    if (items.length > 100) items.removeRange(100, items.length);
    await prefs.setString(
      _storageKey,
      jsonEncode(items.map((value) => value.toJson()).toList()),
    );
  }

  /// Loads this installation's previously saved inbox without enabling FCM.
  Future<void> loadSavedInbox() async {
    await _load();
    notifyListeners();
  }

  Future<void> initialize({
    required ValueChanged<Map<String, dynamic>> onTap,
  }) async {
    if (_initialized) return;
    onNotificationTap = onTap;

    await _load();
    notifyListeners();
    await _messaging.requestPermission(alert: true, badge: true, sound: true);
    final registrationToken = await _messaging.getToken();
    if (registrationToken != null && registrationToken.isNotEmpty) {
      unawaited(_registerVendorToken(registrationToken, force: true));
    }
    _tokenRefreshSubscription ??= _messaging.onTokenRefresh.listen(
      (token) => _registerVendorToken(token),
    );

    await _localNotifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final decoded = jsonDecode(payload);
          if (decoded is Map<String, dynamic>) {
            onNotificationTap?.call(decoded);
          }
        } catch (error) {
          debugPrint('Invalid vendor notification payload: $error');
        }
      },
    );

    final android = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        channelName,
        description: 'New customer bookings and show updates.',
        importance: Importance.high,
      ),
    );
    await android?.requestNotificationsPermission();

    _foregroundSubscription = FirebaseMessaging.onMessage.listen(
      _onForegroundMessage,
    );
    _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      _onOpenedMessage,
    );

    final launchDetails = await _localNotifications
        .getNotificationAppLaunchDetails();
    final payload = launchDetails?.notificationResponse?.payload;
    if (launchDetails?.didNotificationLaunchApp == true &&
        payload != null &&
        payload.isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map<String, dynamic>) _pendingLocalTap = decoded;
      } catch (error) {
        debugPrint('Invalid launch notification payload: $error');
      }
    }

    _initialized = true;
  }

  Future<void> _registerVendorToken(
    String token, {
    bool force = false,
  }) async {
    if (token.length <= 20) return;
    final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
    try {
      // Client reads are denied by Firestore rules. Use local state to avoid
      // redundant token-refresh writes; always re-register once at app startup.
      final preferences = await SharedPreferences.getInstance();
      const registeredTokenKey = 'vendor_fcm_registered_token_v1';
      if (!force && preferences.getString(registeredTokenKey) == token) {
        return;
      }
      await _firestore.collection('vendorPushRegistration').doc('primary').set({
        'token': token,
        'platform': platform,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await preferences.setString(registeredTokenKey, token);
    } catch (error) {
      // Do not include the registration token in logs.
      debugPrint('Could not register Vendor push device: $error');
    }
  }

  Future<void> handleInitialMessage() async {
    if (_pendingLocalTap != null) {
      final data = _pendingLocalTap!;
      _pendingLocalTap = null;
      onNotificationTap?.call(data);
      return;
    }
    final message = await _messaging.getInitialMessage();
    if (message == null) return;
    final item = VendorNotification.fromRemoteMessage(message);
    await _upsert(item);
    await _markRead(item.id);
    onNotificationTap?.call(message.data);
  }

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    final item = VendorNotification.fromRemoteMessage(message);
    await _upsert(item);
    if (item.title.isEmpty && item.body.isEmpty) return;
    await _localNotifications.show(
      item.id.hashCode & 0x7fffffff,
      item.title,
      item.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'New customer bookings and show updates.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: jsonEncode(item.data),
    );
  }

  Future<void> _onOpenedMessage(RemoteMessage message) async {
    final item = VendorNotification.fromRemoteMessage(message);
    await _upsert(item);
    await _markRead(item.id);
    onNotificationTap?.call(message.data);
  }

  Future<void> refresh() async {
    await _load();
    notifyListeners();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(_storageKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _items
          ..clear()
          ..addAll(
            decoded.whereType<Map>().map(
              (item) =>
                  VendorNotification.fromJson(Map<String, dynamic>.from(item)),
            ),
          );
      }
    } catch (error) {
      debugPrint('Could not read vendor notification history: $error');
    }
  }

  Future<void> _upsert(VendorNotification item) async {
    final index = _items.indexWhere((existing) => existing.id == item.id);
    if (index >= 0) {
      _items[index] = item.copyWith(isRead: _items[index].isRead);
    } else {
      _items.insert(0, item);
    }
    if (_items.length > 100) _items.removeRange(100, _items.length);
    await _save();
    notifyListeners();
  }

  Future<void> markRead(String id) => _markRead(id);

  Future<void> _markRead(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index < 0) return;
    _items[index] = _items[index].copyWith(isRead: true);
    await _save();
    notifyListeners();
  }

  Future<void> markAllRead() async {
    for (var i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(isRead: true);
    }
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(_items.map((item) => item.toJson()).toList()),
    );
  }

  @override
  void dispose() {
    _foregroundSubscription?.cancel();
    _openedSubscription?.cancel();
    _tokenRefreshSubscription?.cancel();
    super.dispose();
  }
}

/// Background FCM handler. The system displays notification payloads while
/// the app is backgrounded/terminated; this handler also saves the inbox item.
@pragma('vm:entry-point')
Future<void> vendorFirebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  DartPluginRegistrant.ensureInitialized();
  final item = VendorNotification.fromRemoteMessage(message);
  await VendorNotificationService._persistItem(item);

  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ),
  );
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      VendorNotificationService.channelId,
      VendorNotificationService.channelName,
      description: 'New customer bookings and show updates.',
      importance: Importance.high,
    ),
  );
  if (item.title.isNotEmpty || item.body.isNotEmpty) {
    await plugin.show(
      item.id.hashCode & 0x7fffffff,
      item.title,
      item.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          VendorNotificationService.channelId,
          VendorNotificationService.channelName,
          channelDescription: 'New customer bookings and show updates.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: jsonEncode(item.data),
    );
  }
}

class VendorNotification {
  const VendorNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.data,
    required this.receivedAt,
    required this.isRead,
  });

  final String id;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime receivedAt;
  final bool isRead;

  factory VendorNotification.fromRemoteMessage(RemoteMessage message) {
    return VendorNotification(
      id: message.data['notificationId']?.toString().isNotEmpty == true
          ? message.data['notificationId'].toString()
          : message.messageId ??
                DateTime.now().microsecondsSinceEpoch.toString(),
      title:
          message.notification?.title ??
          message.data['title']?.toString() ??
          '',
      body:
          message.notification?.body ?? message.data['body']?.toString() ?? '',
      data: Map<String, dynamic>.from(message.data),
      receivedAt: message.sentTime ?? DateTime.now(),
      isRead: false,
    );
  }

  factory VendorNotification.fromJson(Map<String, dynamic> json) {
    return VendorNotification(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      data: Map<String, dynamic>.from(json['data'] as Map? ?? const {}),
      receivedAt:
          DateTime.tryParse(json['receivedAt'] as String? ?? '') ??
          DateTime.now(),
      isRead: json['isRead'] as bool? ?? false,
    );
  }

  VendorNotification copyWith({bool? isRead}) => VendorNotification(
    id: id,
    title: title,
    body: body,
    data: data,
    receivedAt: receivedAt,
    isRead: isRead ?? this.isRead,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'data': data,
    'receivedAt': receivedAt.toIso8601String(),
    'isRead': isRead,
  };
}
