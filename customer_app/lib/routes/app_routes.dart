import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../services/auth_service.dart';

/// Named routes used by the Customer app.
abstract final class CustomerRoutes {
  static const signIn = '/customer/sign-in';
  static const signUp = '/customer/sign-up';
  static const showDetails = '/customer/show-details';
  static const booking = '/customer/booking';
  static const notifications = '/customer/notifications';
  static const myBookings = '/customer/my-bookings';
  static const notificationDetails = '/customer/notification-details';
}

class CustomerAuthRouteArgs {
  const CustomerAuthRouteArgs({required this.authService});

  final AuthService authService;
}

class CustomerShowDetailsRouteArgs {
  const CustomerShowDetailsRouteArgs({
    required this.showId,
    this.showService,
    this.onSlotSelected,
  });

  final String showId;
  final ShowService? showService;
  final void Function(ShowModel show, SlotModel slot)? onSlotSelected;
}

class CustomerBookingRouteArgs {
  const CustomerBookingRouteArgs({
    required this.showId,
    required this.slotId,
    this.showTitle,
    this.slotLabel,
    this.userId,
    this.bookingService,
    this.auth,
    this.authService,
  });

  final String showId;
  final String slotId;
  final String? showTitle;
  final String? slotLabel;
  final String? userId;
  final BookingService? bookingService;
  final FirebaseAuth? auth;
  final AuthService? authService;
}

class CustomerNotificationsRouteArgs {
  const CustomerNotificationsRouteArgs({
    required this.userId,
    required this.onOpen,
    this.firestore,
  });

  final String userId;
  final void Function(Map<String, dynamic>) onOpen;
  final FirebaseFirestore? firestore;
}

class CustomerNotificationDetailsRouteArgs {
  const CustomerNotificationDetailsRouteArgs({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;
}
