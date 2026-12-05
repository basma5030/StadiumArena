class FirestoreCollections {
  static const String shows = 'shows';
  static const String users = 'users';
  static const String bookings = 'bookings';
  static const String notifications = 'notifications';
  static const String vendorDevices = 'vendorDevices';

  static const String slots = 'slots';
}

class StadiumLimits {
  static const int totalSeats = 47;
  static const int minSeatNumber = 1;
  static const int maxSeatNumber = 47;
  static const int maxSlotsPerShow = 5;
}

class ShowStatus {
  static const String active = 'active';
  static const String cancelled = 'cancelled';
  static const String completed = 'completed';
}

class SlotStatus {
  static const String available = 'available';
  static const String full = 'full';
  static const String cancelled = 'cancelled';
}
