import 'package:cloud_firestore/cloud_firestore.dart';

import '../firestore_constants.dart';
import '../models/show_model.dart';
import '../models/slot_model.dart';

class ShowService {
  final FirebaseFirestore _firestore;

  ShowService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _shows =>
      _firestore.collection(FirestoreCollections.shows);

  Stream<List<ShowModel>> watchActiveShows() {
    return _shows
        .where('status', isEqualTo: ShowStatus.active)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(ShowModel.fromFirestore).toList());
  }

  Future<ShowModel?> getShow(String showId) async {
    final document = await _shows.doc(showId).get();

    if (!document.exists) return null;

    return ShowModel.fromFirestore(document);
  }

  Stream<List<SlotModel>> watchSlots(String showId) {
    return _shows
        .doc(showId)
        .collection(FirestoreCollections.slots)
        .orderBy('startAt')
        .snapshots()
        .map((snapshot) => snapshot.docs.map(SlotModel.fromFirestore).toList());
  }

  CollectionReference<Map<String, dynamic>> _slots(String showId) =>
      _shows.doc(showId).collection(FirestoreCollections.slots);

  Future<void> createShow({
    required ShowModel show,
    required List<SlotModel> slots,
  }) async {
    _validateShow(show);
    _validateDailySlotLimit(slots);

    if (slots.isEmpty) {
      throw ArgumentError('A show must have at least one slot.');
    }

    if (slots.length > 500) {
      throw ArgumentError('Too many slots for one batch.');
    }

    final showRef = _shows.doc(show.id);
    final batch = _firestore.batch();

    batch.set(showRef, {
      ...show.toFirestore(),
      'titleLowercase': show.title.trim().toLowerCase(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    for (final slot in slots) {
      _validateNewSlot(slot);
      batch.set(_slots(show.id).doc(slot.id), slot.toFirestore());
    }

    await batch.commit();
  }

  Future<void> updateShow(ShowModel show) async {
    _validateShow(show);

    final showRef = _shows.doc(show.id);
    final existing = await showRef.get();

    if (!existing.exists) {
      throw StateError('Show does not exist.');
    }

    final data = show.toFirestore()
      ..remove('createdAt')
      ..['titleLowercase'] = show.title.trim().toLowerCase();

    await showRef.update(data);
  }

  Future<void> deleteShow(String showId) async {
    final showRef = _shows.doc(showId);
    final showSnapshot = await showRef.get();

    if (!showSnapshot.exists) {
      throw StateError('Show does not exist.');
    }

    final bookings = await _firestore
        .collection(FirestoreCollections.bookings)
        .where('showId', isEqualTo: showId)
        .get();

    final hasConfirmedBookings = bookings.docs.any(
      (doc) => doc.data()['status'] == 'confirmed',
    );

    if (hasConfirmedBookings) {
      throw StateError('Cannot delete a show with confirmed bookings.');
    }

    final slotsSnapshot = await _slots(showId).get();

    if (slotsSnapshot.docs.length > 499) {
      throw StateError('Too many slots to delete in one batch.');
    }

    final batch = _firestore.batch();

    for (final slot in slotsSnapshot.docs) {
      batch.delete(slot.reference);
    }

    batch.delete(showRef);
    await batch.commit();
  }

  Future<void> addSlot({
    required String showId,
    required SlotModel slot,
  }) async {
    _validateNewSlot(slot);

    final showRef = _shows.doc(showId);
    final show = await showRef.get();

    if (!show.exists) {
      throw StateError('Show does not exist.');
    }

    final existingSlots = await _slots(showId).get();

    _ensureDailyLimit(
      [...existingSlots.docs.map(SlotModel.fromFirestore), slot],
      slot.startAt,
      excludingSlotId: slot.id,
    );

    await _slots(showId).doc(slot.id).set(slot.toFirestore());
  }

  Future<void> updateSlot({
    required String showId,
    required SlotModel slot,
  }) async {
    if (slot.id.trim().isEmpty || slot.label.trim().isEmpty) {
      throw ArgumentError('Slot ID and label are required.');
    }

    if (slot.totalSeats != StadiumLimits.totalSeats) {
      throw ArgumentError('Each slot must have exactly 47 seats.');
    }

    final slotRef = _slots(showId).doc(slot.id);
    final existing = await slotRef.get();

    if (!existing.exists) {
      throw StateError('Slot does not exist.');
    }

    final current = SlotModel.fromFirestore(existing);

    final allSlots = await _slots(showId).get();

    _ensureDailyLimit(
      allSlots.docs.map(SlotModel.fromFirestore).toList(),
      slot.startAt,
      excludingSlotId: slot.id,
    );

    // Booking data is managed by the booking workflow, not the vendor.
    await slotRef.update({
      'label': slot.label.trim(),
      'startAt': Timestamp.fromDate(slot.startAt),
      'totalSeats': current.totalSeats,
      'bookedSeats': current.bookedSeats,
      'totalBooked': current.totalBooked,
      'status': current.status,
    });
  }

  Future<void> deleteSlot({
    required String showId,
    required String slotId,
  }) async {
    final slotRef = _slots(showId).doc(slotId);
    final snapshot = await slotRef.get();

    if (!snapshot.exists) {
      throw StateError('Slot does not exist.');
    }

    final slot = SlotModel.fromFirestore(snapshot);

    if (slot.totalBooked > 0 || slot.bookedSeats.isNotEmpty) {
      throw StateError('Cannot delete a slot containing booked seats.');
    }

    final bookings = await _firestore
        .collection(FirestoreCollections.bookings)
        .where('showId', isEqualTo: showId)
        .where('slotId', isEqualTo: slotId)
        .get();

    if (bookings.docs.any((doc) => doc.data()['status'] == 'confirmed')) {
      throw StateError('Cannot delete a slot with confirmed bookings.');
    }

    await slotRef.delete();
  }

  void _validateShow(ShowModel show) {
    if (show.id.trim().isEmpty ||
        show.title.trim().isEmpty ||
        show.description.trim().isEmpty) {
      throw ArgumentError('Show ID, title and description are required.');
    }

    if (show.status != ShowStatus.active &&
        show.status != ShowStatus.cancelled &&
        show.status != ShowStatus.completed) {
      throw ArgumentError('Invalid show status.');
    }
  }

  void _validateNewSlot(SlotModel slot) {
    if (slot.id.trim().isEmpty || slot.label.trim().isEmpty) {
      throw ArgumentError('Slot ID and label are required.');
    }

    if (slot.totalSeats != StadiumLimits.totalSeats ||
        slot.bookedSeats.isNotEmpty ||
        slot.totalBooked != 0 ||
        slot.status != SlotStatus.available) {
      throw ArgumentError(
        'A new slot must start empty with exactly 47 available seats.',
      );
    }
  }

  void _validateDailySlotLimit(List<SlotModel> slots) {
    final counts = <String, int>{};

    for (final slot in slots) {
      final key = _dayKey(slot.startAt);
      counts[key] = (counts[key] ?? 0) + 1;

      if (counts[key]! > StadiumLimits.maxSlotsPerShow) {
        throw ArgumentError('A show cannot have more than 5 slots per day.');
      }
    }
  }

  void _ensureDailyLimit(
    List<SlotModel> slots,
    DateTime date, {
    String? excludingSlotId,
  }) {
    final count = slots.where((slot) {
      return slot.id != excludingSlotId &&
          _dayKey(slot.startAt) == _dayKey(date);
    }).length;

    if (count >= StadiumLimits.maxSlotsPerShow) {
      throw StateError('A show cannot have more than 5 slots per day.');
    }
  }

  String _dayKey(DateTime date) => '${date.year}-${date.month}-${date.day}';
}
