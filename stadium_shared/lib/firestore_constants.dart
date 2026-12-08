class FirestoreCollections {
  static const String shows = 'shows';
  static const String users = 'users';
  static const String bookings = 'bookings';

  static const String slots = 'slots';
}

class StadiumLimits {
  static const int totalSeats = 47;
  static const int minSeatNumber = 1;
  static const int maxSeatNumber = 47;

  /// Maximum number of slots for the whole show (not per day).
  static const int maxSlotsPerShow = 5;

  /// Stable document IDs make the five-slot ceiling enforceable in Firestore Rules.
  static const List<String> slotIds = [
    'slot-1', 'slot-2', 'slot-3', 'slot-4', 'slot-5',
  ];

  static bool isValidSlotId(String id) => slotIds.contains(id);

  /// Maximum size of the Base64 image string stored in a show document.
  /// Base64 is ASCII, so characters == bytes. Must match firestore.rules.
  static const int maxImageBase64Bytes = 700 * 1024;

  /// Firestore hard limit for one document (1 MiB).
  static const int maxDocumentBytes = 1024 * 1024;

  /// Firestore limit for writes in one batch or transaction.
  static const int maxBatchWrites = 500;

  static const int maxTitleLength = 100;
  static const int maxDescriptionLength = 2000;
  static const int maxSlotLabelLength = 60;
}

class ShowStatus {
  static const String active = 'active';
  static const String cancelled = 'cancelled';
  static const String completed = 'completed';

  static const List<String> values = [active, cancelled, completed];
}

class SlotStatus {
  static const String available = 'available';
  static const String full = 'full';
  static const String cancelled = 'cancelled';

  static const List<String> values = [available, full, cancelled];
}

class BookingStatus {
  /// The only booking status in the current design (no cancellation).
  static const String confirmed = 'confirmed';

  static const List<String> values = [confirmed];
}
