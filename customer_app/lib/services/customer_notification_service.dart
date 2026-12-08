import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class CustomerNotificationService {
  CustomerNotificationService({
    FirebaseMessaging? messaging,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    FlutterLocalNotificationsPlugin? localNotifications,
  }) : _messaging = messaging ?? FirebaseMessaging.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'stadium_alerts';
  static const String channelName = 'Stadium Arena alerts';

  final FirebaseMessaging _messaging;
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FlutterLocalNotificationsPlugin _localNotifications;

  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<User?>? _authSubscription;
  ValueChanged<Map<String, dynamic>>? onNotificationTap;
  Map<String, dynamic>? _pendingLocalTap;
  String? _registeredUid;
  String? _registeredToken;

  Future<void> initialize({
    required ValueChanged<Map<String, dynamic>> onTap,
  }) async {
    onNotificationTap = onTap;
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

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
          debugPrint('Invalid customer notification payload: $error');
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
        description: 'Show updates and booking notifications.',
        importance: Importance.high,
      ),
    );
    await android?.requestNotificationsPermission();

    _foregroundSubscription = FirebaseMessaging.onMessage.listen(
      _showForegroundNotification,
    );
    _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => onNotificationTap?.call(message.data),
    );
    _tokenSubscription = _messaging.onTokenRefresh.listen(_registerToken);
    _authSubscription = _auth.authStateChanges().listen(_onAuthChanged);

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
        debugPrint('Invalid customer launch notification payload: $error');
      }
    }

    await _registerTokenForCurrentUser();
  }

  Future<void> handleInitialMessage() async {
    if (_pendingLocalTap != null) {
      final data = _pendingLocalTap!;
      _pendingLocalTap = null;
      onNotificationTap?.call(data);
      return;
    }
    final message = await _messaging.getInitialMessage();
    if (message != null) onNotificationTap?.call(message.data);
  }

  Future<void> _onAuthChanged(User? user) async {
    final previousUid = _registeredUid;
    if (previousUid != null && previousUid != user?.uid) {
      await _removeToken(previousUid);
      _registeredUid = null;
    }
    if (user != null) await _registerTokenForCurrentUser();
  }

  Future<void> _registerTokenForCurrentUser() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final token = await _messaging.getToken();
    if (token != null && token.isNotEmpty) await _registerToken(token);
  }

  Future<void> _registerToken(String token) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final previousToken = _registeredToken;
    final previousUid = _registeredUid;
    if (previousToken != null &&
        previousUid == user.uid &&
        previousToken != token) {
      try {
        await _firestore
            .collection('users')
            .doc(user.uid)
            .collection('devices')
            .doc(previousToken)
            .delete();
      } catch (error) {
        debugPrint('Could not remove rotated customer push token: $error');
      }
    }
    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('devices')
          .doc(token)
          .set({
            'token': token,
            'platform': defaultTargetPlatform == TargetPlatform.iOS
                ? 'ios'
                : 'android',
            'updatedAt': FieldValue.serverTimestamp(),
          });
      _registeredUid = user.uid;
      _registeredToken = token;
    } catch (error) {
      debugPrint('Could not register customer push token: $error');
    }
  }

  Future<void> unregisterCurrentDevice() async {
    final uid = _registeredUid ?? _auth.currentUser?.uid;
    if (uid == null) return;
    await _removeToken(uid);
    _registeredUid = null;
    _registeredToken = null;
  }

  Future<void> _removeToken(String uid) async {
    final token = _registeredToken ?? await _messaging.getToken();
    if (token == null || token.isEmpty) return;
    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .doc(token)
          .delete();
    } catch (error) {
      debugPrint('Could not unregister customer push token: $error');
    }
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final title = message.notification?.title ?? 'Stadium Arena';
    final body = message.notification?.body ?? '';
    if (body.isEmpty) return;
    await _localNotifications.show(
      message.data['notificationId']?.hashCode ?? message.hashCode,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'Show updates and booking notifications.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: jsonEncode(message.data),
    );
  }

  Future<void> dispose() async {
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    await _tokenSubscription?.cancel();
    await _authSubscription?.cancel();
  }
}

/// Pushes include a notification payload, so Android/iOS display them while
/// the app is backgrounded or terminated. The trusted Function has already
/// persisted the inbox record in Firestore.
@pragma('vm:entry-point')
Future<void> customerFirebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {}
