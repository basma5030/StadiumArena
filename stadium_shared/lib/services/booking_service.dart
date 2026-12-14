import 'package:cloud_firestore/cloud_firestore.dart';

import '../firestore_constants.dart';
import '../models/booking_model.dart';
import '../models/slot_model.dart';
import 'booking_exceptions.dart';

/// Seat booking for the Customer app (Member 5).
///
/// A booking is ONE Firestore transaction that:
/// 1. reads the slot (and the show) at its latest state,
/// 2. checks that every requested seat is still free,
/// 3. creates `bookings/{bookingId}` and adds the seats to the slot's
///    `bookedSeats` / `totalBooked` / `status` together.
///
/// If two customers try to book the same seat at the same time, Firestore
/// retries the losing transaction with fresh data; it then sees the seat as
/// booked and fails with [SeatsTakenException]. Only one booking succeeds.
///
/// The vendor never calls this service and never reads `bookings`.
class BookingService {
  final FirebaseFirestore _firestore;
  final DateTime Function() _clock;

  BookingService({FirebaseFirestore? firestore, DateTime Function()? clock})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _clock = clock ?? DateTime.now;

  CollectionReference<Map<String, dynamic>> get _bookings =>
      _firestore.collection(FirestoreCollections.bookings);

  DocumentReference<Map<String, dynamic>> _show(String showId) =>
      _firestore.collection(FirestoreCollections.shows).doc(showId);

  DocumentReference<Map<String, dynamic>> _slot(String showId, String slotId) =>
      _show(showId).collection(FirestoreCollections.slots).doc(slotId);

  /// A new random booking ID. Generate it once per "Confirm" press and pass
  /// the same ID when retrying that request, so a retry can never create a
  /// second booking (idempotency).
  String newBookingId() => _bookings.doc().id;

  /// Live updates of one slot, for the seat grid.
  ///
  /// Emits a [BookingException] (`slotNotFound`) error when the slot does not
  /// exist or was deleted.
  Stream<SlotModel> watchSlot(String showId, String slotId) {
    return _slot(showId, slotId).snapshots().map((snapshot) {
      if (!snapshot.exists) {
        throw const BookingException(
          BookingError.slotNotFound,
          'This time slot is no longer available.',
        );
      }
      return SlotModel.fromFirestore(snapshot);
    });
  }

  /// Books [seats] in a slot for [userId] atomically and returns the
  /// confirmed booking.
  ///
  /// Throws:
  /// * [SeatsTakenException] if any seat is already booked (nothing written);
  /// * [BookingException] for invalid seats, a missing/cancelled/full slot,
  ///   an inactive show, or a missing user.
  ///
  /// Calling it again with the same [bookingId] after a success returns the
  /// existing booking instead of booking twice.
  Future<BookingModel> bookSeats({
    required String showId,
    required String slotId,
    required String userId,
    required List<int> seats,
    String? bookingId,
  }) async {
    if (userId.isEmpty) {
      throw const BookingException(
        BookingError.notSignedIn,
        'Please sign in to book seats.',
      );
    }

    final List<int> requested;
    try {
      requested = BookingModel.validateSeats(seats);
    } on ArgumentError catch (error) {
      throw BookingException(
        BookingError.invalidSeats,
        error.message?.toString() ?? 'Invalid seats.',
      );
    }

    final bookingRef = _bookings.doc(bookingId ?? newBookingId());
    final showRef = _show(showId);
    final slotRef = _slot(showId, slotId);

    return _firestore.runTransaction<BookingModel>((transaction) async {
      // --- reads (all before any write) ---
      final existingBooking = await transaction.get(bookingRef);
      if (existingBooking.exists) {
        final existing = BookingModel.fromFirestore(existingBooking);
        if (existing.userId == userId &&
            existing.showId == showId &&
            existing.slotId == slotId) {
          // Retry of a request that already succeeded.
          return existing;
        }
        throw const BookingException(
          BookingError.bookingIdConflict,
          'Booking ID already used. Please try again.',
        );
      }

      final showSnapshot = await transaction.get(showRef);
      if (!showSnapshot.exists ||
          showSnapshot.data()?['status'] != ShowStatus.active) {
        throw const BookingException(
          BookingError.showNotActive,
          'This show is no longer available for booking.',
        );
      }

      final slotSnapshot = await transaction.get(slotRef);
      if (!slotSnapshot.exists) {
        throw const BookingException(
          BookingError.slotNotFound,
          'This time slot is no longer available.',
        );
      }
      final slot = SlotModel.fromFirestore(slotSnapshot);
      final showData = showSnapshot.data()!;
      final showTitle = showData['title'] as String;
      final rawShowDate = showData['showDate'];
      final showDate = rawShowDate is Timestamp
          ? rawShowDate.toDate()
          : rawShowDate as DateTime;

      if (!slot.startAt.isAfter(_clock())) {
        throw const BookingException(
          BookingError.slotExpired,
          'This time slot has already started. Booking is closed.',
        );
      }

      if (slot.status == SlotStatus.cancelled) {
        throw const BookingException(
          BookingError.slotCancelled,
          'This time slot was cancelled.',
        );
      }

      final alreadyBooked = slot.bookedSeats.toSet();
      if (alreadyBooked.length >= StadiumLimits.totalSeats) {
        throw const BookingException(
          BookingError.slotFull,
          'This time slot is fully booked.',
        );
      }

      final taken = requested.where(alreadyBooked.contains).toList();
      if (taken.isNotEmpty) {
        throw SeatsTakenException(taken);
      }

      // --- writes ---
      final newBookedSeats = [...alreadyBooked, ...requested]..sort();
      final totalBooked = newBookedSeats.length;

      transaction.set(bookingRef, {
        'userId': userId,
        'showId': showId,
        'slotId': slotId,
        'seats': requested,
        'seatCount': requested.length,
        'status': BookingStatus.confirmed,
        'createdAt': FieldValue.serverTimestamp(),
        'showTitle': showTitle,
        'showDate': showData['showDate'],
        'slotLabel': slot.label,
        'slotStartAt': slotSnapshot.data()!['startAt'],
      });

      transaction.update(slotRef, {
        'bookedSeats': newBookedSeats,
        'totalBooked': totalBooked,
        'status': totalBooked >= StadiumLimits.totalSeats
            ? SlotStatus.full
            : SlotStatus.available,
        // Lets the security rules check that this slot update and the new
        // booking document belong to the same transaction.
        'lastBookingId': bookingRef.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      return BookingModel(
        id: bookingRef.id,
        userId: userId,
        showId: showId,
        slotId: slotId,
        seats: requested,
        seatCount: requested.length,
        status: BookingStatus.confirmed,
        showTitle: showTitle,
        showDate: showDate,
        slotLabel: slot.label,
        slotStartAt: slot.startAt,
      );
    });
  }
}
