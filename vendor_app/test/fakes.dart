import 'package:vendor_app/notifications/booking_notifier.dart';

/// Records notifications instead of showing them.
class FakeNotifier implements BookingNotifier {
  final List<String> bodies = [];
  final List<String> titles = [];

  @override
  Future<void> init() async {}

  @override
  Future<void> showNewBooking({
    required int id,
    required String title,
    required String body,
  }) async {
    titles.add(title);
    bodies.add(body);
  }
}
