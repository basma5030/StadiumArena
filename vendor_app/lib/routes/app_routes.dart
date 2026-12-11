import 'package:stadium_shared/stadium_shared.dart';

/// Named routes used by the Vendor app.
abstract final class VendorRoutes {
  static const showForm = '/vendor/show-form';
  static const showDetails = '/vendor/show-details';
  static const slotSeats = '/vendor/slot-seats';
  static const cameraCapture = '/vendor/camera-capture';
  static const notifications = '/vendor/notifications';
}

class VendorShowFormRouteArgs {
  const VendorShowFormRouteArgs({this.existing});

  final ShowModel? existing;
}

class VendorShowDetailsRouteArgs {
  const VendorShowDetailsRouteArgs({required this.showId});

  final String showId;
}

class VendorSlotSeatsRouteArgs {
  const VendorSlotSeatsRouteArgs({
    required this.showId,
    required this.showTitle,
    required this.slotId,
  });

  final String showId;
  final String showTitle;
  final String slotId;
}
