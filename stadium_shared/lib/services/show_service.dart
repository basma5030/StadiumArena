import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../firestore_constants.dart';
import '../models/show_model.dart';
import '../models/slot_model.dart';
import 'firestore_document_size.dart';
import 'show_service_exception.dart';

/// Shows & slots API shared by both apps.
///
/// * Customer app: [watchActiveShows], [searchShows], [getShow], [watchSlots].
/// * Vendor app: everything above + create/update/delete for shows and slots.
///
/// Business rules enforced here (and repeated in `firestore.rules`):
/// * at most [StadiumLimits.maxSlotsPerShow] slots for the whole show;
/// * every slot has exactly 47 seats and starts empty;
/// * a slot's `startAt` is on the same calendar day as the show's `showDate`;
/// * existing document IDs are never overwritten;
/// * booking fields (`bookedSeats`, `totalBooked`) are never written by the
///   vendor; `startAt` cannot change once a seat is booked;
/// * deleting a show with booked seats is a soft delete (`cancelled`);
///   a slot with booked seats can only be cancelled, never deleted.
///
/// The vendor never reads the `bookings` collection: booked seats are taken
/// from the slot documents only.
class ShowService {
  final FirebaseFirestore _firestore;

  ShowService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _shows =>
      _firestore.collection(FirestoreCollections.shows);

  CollectionReference<Map<String, dynamic>> _slots(String showId) =>
      _shows.doc(showId).collection(FirestoreCollections.slots);

  // ---------------------------------------------------------------------------
  // IDs
  // ---------------------------------------------------------------------------

  /// A new random Firestore ID for a show (nothing is written).
  String newShowId() => _shows.doc().id;

  /// Returns the first unused stable slot ID. The transaction in [addSlot]
  /// rechecks availability, so concurrent callers cannot overwrite each other.
  Future<String> nextAvailableSlotId(String showId) async {
    final snapshot = await _slots(showId).get();
    final existingIds = snapshot.docs.map((doc) => doc.id).toSet();
    for (final id in StadiumLimits.slotIds) {
      if (!existingIds.contains(id)) return id;
    }
    throw const ShowServiceException(
      ShowServiceError.slotLimitReached,
      'This show already has ${StadiumLimits.maxSlotsPerShow} slots (the maximum).',
    );
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Active shows available for customer discovery, newest first.
  /// Cancelled/completed shows remain readable through [getShow] for booking history.
  Stream<List<ShowModel>> watchActiveShows() {
    return _shows
        .where('status', isEqualTo: ShowStatus.active)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => _parseShows(snapshot.docs));
  }

  /// All shows for the Vendor dashboard, including cancelled/completed shows.
  /// Customer discovery must continue using [watchActiveShows].
  Stream<List<ShowModel>> watchVendorShows() {
    return _shows
        .where('status', whereIn: ShowStatus.values)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => _parseShows(snapshot.docs));
  }

  /// Active shows whose title contains [query] (case-insensitive).
  /// Cancelled/completed shows are excluded from customer discovery.
  Future<List<ShowModel>> searchShows(String query, {int limit = 20}) async {
    final normalized = normalizeTitle(query);
    if (normalized.isEmpty) return const [];

    // Firestore does not support substring matching natively. Fetch active
    // shows only, then apply the same case-insensitive contains rule as the UI.
    final snapshot = await _shows
        .where('status', isEqualTo: ShowStatus.active)
        .orderBy('titleLowercase')
        .get();

    return _parseShows(snapshot.docs)
        .where((show) => isShowCurrentOrUpcoming(show))
        .where((show) => matchesSearch(show, normalized))
        .take(limit)
        .toList(growable: false);
  }

  Future<ShowModel?> getShow(String showId) async {
    final document = await _shows.doc(showId).get();

    if (!document.exists) return null;

    return ShowModel.fromFirestore(document);
  }

  /// Slots of [showId] ordered by `startAt`. Invalid documents are skipped.
  Stream<List<SlotModel>> watchSlots(String showId) {
    return _slots(showId)
        .orderBy('startAt')
        .snapshots()
        .map((snapshot) => _parseSlots(snapshot.docs));
  }

  // ---------------------------------------------------------------------------
  // Shows
  // ---------------------------------------------------------------------------

  /// Creates a new show with 1–5 initial slots atomically.
  ///
  /// Throws [ShowServiceException] with [ShowServiceError.alreadyExists] if a
  /// document with `show.id` exists — it is never overwritten.
  Future<void> createShow({
    required ShowModel show,
    List<SlotModel> slots = const [],
  }) async {
    _validateShowFields(show);
    _validateImage(show.imageBase64, required: true);

    final showDate = dateOnly(show.showDate);

    if (slots.isEmpty) {
      throw const ShowServiceException(
        ShowServiceError.invalidData,
        'Add at least one time slot before creating the show.',
      );
    }

    if (slots.length > StadiumLimits.maxSlotsPerShow) {
      throw const ShowServiceException(
        ShowServiceError.slotLimitReached,
        'A show can have at most ${StadiumLimits.maxSlotsPerShow} slots.',
      );
    }

    final slotIds = <String>{};
    for (final slot in slots) {
      _validateNewSlot(slot);
      _ensureSameDay(slot.startAt, showDate);
      if (!slotIds.add(slot.id)) {
        throw ShowServiceException(
          ShowServiceError.alreadyExists,
          'Duplicate slot ID "${slot.id}".',
        );
      }
    }

    // Show document + one write per slot.
    _ensureWriteLimit(1 + slots.length);

    final showRef = _shows.doc(show.id);
    final showData = <String, dynamic>{
      'title': show.title.trim(),
      'description': show.description.trim(),
      'imageBase64': show.imageBase64,
      'showDate': Timestamp.fromDate(showDate),
      'status': ShowStatus.active,
      'titleLowercase': normalizeTitle(show.title),
      'slotCount': slots.length,
      'createdAt': FieldValue.serverTimestamp(),
    };
    _ensureDocumentSize(showRef.path, showData);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(showRef);
      if (existing.exists) {
        throw ShowServiceException(
          ShowServiceError.alreadyExists,
          'A show with ID "${show.id}" already exists.',
        );
      }

      transaction.set(showRef, showData);

      for (final slot in slots) {
        transaction.set(_slots(show.id).doc(slot.id), _newSlotData(slot));
      }
    });
  }

  /// Updates title, description, image and date of an active show.
  ///
  /// `createdAt`, `status`, `slotCount` and all booking data are never
  /// touched. When the date changes, every slot is moved to the new day at
  /// the same time of day; this is refused if any slot has booked seats.
  Future<void> updateShow(ShowModel show, {String editReason = ''}) async {
    _validateShowFields(show);
    _validateImage(show.imageBase64, required: false);

    final newDate = dateOnly(show.showDate);
    final showRef = _shows.doc(show.id);

    // Slot IDs are a fixed, bounded set. Read all five document references
    // inside the transaction so a slot created concurrently cannot be missed
    // by a pre-transaction collection query.
    final slotRefs = StadiumLimits.slotIds
        .map((id) => _slots(show.id).doc(id))
        .toList(growable: false);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(showRef);
      final current = _requireActiveShow(existing);

      final dateChanged = !isSameDay(current.showDate, newDate);
      final slots = <SlotModel>[];

      if (dateChanged) {
        final slotSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final ref in slotRefs) {
          slotSnapshots.add(await transaction.get(ref));
        }

        for (final snapshot in slotSnapshots) {
          if (!snapshot.exists) continue;
          final slot = SlotModel.fromFirestore(snapshot);
          if (slot.hasBookings) {
            throw const ShowServiceException(
              ShowServiceError.slotHasBookings,
              'The date cannot change because seats are already booked.',
            );
          }
          slots.add(slot);
        }
        _ensureWriteLimit(1 + slots.length);
      }

      final data = <String, dynamic>{
        'title': show.title.trim(),
        'description': show.description.trim(),
        'imageBase64': show.imageBase64,
        'showDate': Timestamp.fromDate(newDate),
        'titleLowercase': normalizeTitle(show.title),
        'lastEditReason': editReason.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Size check on the document as it will look after the update.
      final existingData = existing.data()!;
      final merged = Map<String, dynamic>.of(existingData)..addAll(data);

      // Clean up fields from the old Storage-based design.
      for (final legacy in _legacyShowFields) {
        if (existingData.containsKey(legacy)) {
          data[legacy] = FieldValue.delete();
          merged.remove(legacy);
        }
      }
      _ensureDocumentSize(showRef.path, merged);

      transaction.update(showRef, data);

      for (final slot in slots) {
        final moved = DateTime(
          newDate.year,
          newDate.month,
          newDate.day,
          slot.startAt.hour,
          slot.startAt.minute,
        );
        transaction.update(_slots(show.id).doc(slot.id), {
          'startAt': Timestamp.fromDate(moved),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  /// Deletes a show according to the project policy:
  /// * no booked seats in any slot → hard delete of the show and its slots;
  /// * any booked seat → soft delete: show and slots become `cancelled`,
  ///   booking documents are kept untouched.
  Future<ShowDeletionResult> deleteShow(String showId) async {
    final showRef = _shows.doc(showId);
    final showSnapshot = await showRef.get();
    _requireActiveShow(showSnapshot);

    final slotDocs = (await _slots(showId).get()).docs;
    _ensureWriteLimit(1 + slotDocs.length);

    final slots = _parseSlots(slotDocs);
    final hasBookings =
        slots.any((slot) => slot.hasBookings) ||
        // A slot that could not be parsed is treated as "maybe booked".
        slots.length != slotDocs.length;

    final batch = _firestore.batch();

    if (hasBookings) {
      batch.update(showRef, {
        'status': ShowStatus.cancelled,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      for (final doc in slotDocs) {
        if (doc.data()['status'] == SlotStatus.cancelled) continue;
        batch.update(doc.reference, {
          'status': SlotStatus.cancelled,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
      return ShowDeletionResult.cancelled;
    }

    for (final doc in slotDocs) {
      batch.delete(doc.reference);
    }
    batch.delete(showRef);
    await batch.commit();
    return ShowDeletionResult.deleted;
  }

  // ---------------------------------------------------------------------------
  // Slots
  // ---------------------------------------------------------------------------

  /// Adds an empty 47-seat slot. Fails if the show already has 5 slots, if
  /// the slot ID exists, or if `startAt` is not on the show's date.
  Future<void> addSlot({required String showId, required SlotModel slot}) async {
    _validateNewSlot(slot);

    final showRef = _shows.doc(showId);
    final slotRefs = StadiumLimits.slotIds
        .map((id) => _slots(showId).doc(id))
        .toList(growable: false);

    await _firestore.runTransaction((transaction) async {
      final showSnapshot = await transaction.get(showRef);
      final show = _requireActiveShow(showSnapshot);
      final slotSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final ref in slotRefs) {
        slotSnapshots.add(await transaction.get(ref));
      }

      final existingCount = slotSnapshots.where((snapshot) => snapshot.exists).length;
      final targetIndex = StadiumLimits.slotIds.indexOf(slot.id);
      if (targetIndex < 0) {
        throw const ShowServiceException(
          ShowServiceError.slotLimitReached,
          'Slot IDs must be slot-1 through slot-5.',
        );
      }
      if (slotSnapshots[targetIndex].exists) {
        throw ShowServiceException(
          ShowServiceError.alreadyExists,
          'A slot with ID "${slot.id}" already exists.',
        );
      }
      if (existingCount >= StadiumLimits.maxSlotsPerShow) {
        throw const ShowServiceException(
          ShowServiceError.slotLimitReached,
          'This show already has ${StadiumLimits.maxSlotsPerShow} slots '
          '(the maximum).',
        );
      }

      _ensureSameDay(slot.startAt, show.showDate);
      transaction.set(slotRefs[targetIndex], _newSlotData(slot));
      transaction.update(showRef, {'slotCount': existingCount + 1});
    });
  }

  /// Updates a slot's label and, only when no seat is booked, its `startAt`.
  /// `totalSeats`, `bookedSeats`, `totalBooked` and `status` are never
  /// written here.
  Future<void> updateSlot({
    required String showId,
    required SlotModel slot,
  }) async {
    _validateSlotLabel(slot.label);

    final showRef = _shows.doc(showId);
    final slotRef = _slots(showId).doc(slot.id);

    await _firestore.runTransaction((transaction) async {
      final show = _requireActiveShow(await transaction.get(showRef));
      final snapshot = await transaction.get(slotRef);

      if (!snapshot.exists) {
        throw const ShowServiceException(
          ShowServiceError.notFound,
          'This slot no longer exists.',
        );
      }

      final current = SlotModel.fromFirestore(snapshot);

      if (current.isCancelled) {
        throw const ShowServiceException(
          ShowServiceError.slotCancelled,
          'A cancelled slot cannot be edited.',
        );
      }

      final timeChanged = !current.startAt.isAtSameMomentAs(slot.startAt);
      final data = <String, dynamic>{
        'label': slot.label.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (timeChanged) {
        if (current.hasBookings) {
          throw const ShowServiceException(
            ShowServiceError.slotHasBookings,
            'The time cannot change because seats are already booked. '
            'Only the label can be edited.',
          );
        }
        _ensureSameDay(slot.startAt, show.showDate);
        data['startAt'] = Timestamp.fromDate(slot.startAt);
      }

      transaction.update(slotRef, data);
    });
  }

  /// Hard-deletes a slot that has no booked seats. A slot with booked seats
  /// is rejected with [ShowServiceError.slotHasBookings]; use [cancelSlot].
  Future<void> deleteSlot({
    required String showId,
    required String slotId,
  }) async {
    final showRef = _shows.doc(showId);
    final targetIndex = StadiumLimits.slotIds.indexOf(slotId);
    if (targetIndex < 0) {
      throw const ShowServiceException(
        ShowServiceError.invalidData,
        'Slot IDs must be slot-1 through slot-5.',
      );
    }
    final slotRefs = StadiumLimits.slotIds
        .map((id) => _slots(showId).doc(id))
        .toList(growable: false);

    await _firestore.runTransaction((transaction) async {
      final showSnapshot = await transaction.get(showRef);
      _requireActiveShow(showSnapshot);
      final slotSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final ref in slotRefs) {
        slotSnapshots.add(await transaction.get(ref));
      }
      final snapshot = slotSnapshots[targetIndex];
      if (!snapshot.exists) {
        throw const ShowServiceException(
          ShowServiceError.notFound,
          'This slot no longer exists.',
        );
      }

      final slot = SlotModel.fromFirestore(snapshot);
      if (slot.hasBookings) {
        throw const ShowServiceException(
          ShowServiceError.slotHasBookings,
          'This slot has booked seats and cannot be deleted. '
          'You can cancel it instead.',
        );
      }

      final existingCount = slotSnapshots.where((item) => item.exists).length;
      transaction.delete(slotRefs[targetIndex]);
      transaction.update(showRef, {'slotCount': existingCount - 1});
    });
  }

  /// Stops new bookings on a slot while keeping its booked seats and all
  /// booking documents (status → `cancelled`).
  Future<void> cancelSlot({
    required String showId,
    required String slotId,
  }) async {
    final showRef = _shows.doc(showId);
    final slotRef = _slots(showId).doc(slotId);

    await _firestore.runTransaction((transaction) async {
      _requireActiveShow(await transaction.get(showRef));
      final snapshot = await transaction.get(slotRef);

      if (!snapshot.exists) {
        throw const ShowServiceException(
          ShowServiceError.notFound,
          'This slot no longer exists.',
        );
      }
      if (snapshot.data()?['status'] == SlotStatus.cancelled) return;

      transaction.update(slotRef, {
        'status': SlotStatus.cancelled,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ---------------------------------------------------------------------------
  // Helpers (public static ones are reused by the vendor UI validators)
  // ---------------------------------------------------------------------------

  static String normalizeTitle(String title) => title.trim().toLowerCase();

  /// Matches search queries consistently in the service and customer UI.
  static bool matchesSearch(ShowModel show, String query) {
    final normalized = normalizeTitle(query);
    if (normalized.isEmpty) return true;
    final title = show.titleLowercase ?? normalizeTitle(show.title);
    return title.contains(normalized);
  }

  /// Keep shows visible for the whole calendar day, then expire them.
  static bool isShowCurrentOrUpcoming(ShowModel show, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final showDay = show.showDate.toLocal();
    final today = DateTime(current.year, current.month, current.day);
    final date = DateTime(showDay.year, showDay.month, showDay.day);
    return !date.isBefore(today);
  }

  /// A slot is upcoming only until its scheduled start instant.
  static bool isSlotUpcoming(SlotModel slot, {DateTime? now}) =>
      slot.startAt.isAfter(now ?? DateTime.now());

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<ShowModel> _parseShows(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final shows = <ShowModel>[];
    for (final doc in docs) {
      try {
        shows.add(ShowModel.fromFirestore(doc));
      } catch (error) {
        debugPrint('ShowService: skipping invalid show ${doc.id}: $error');
      }
    }
    return shows;
  }

  List<SlotModel> _parseSlots(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final slots = <SlotModel>[];
    for (final doc in docs) {
      try {
        slots.add(SlotModel.fromFirestore(doc));
      } catch (error) {
        debugPrint('ShowService: skipping invalid slot ${doc.id}: $error');
      }
    }
    return slots;
  }

  ShowModel _requireActiveShow(DocumentSnapshot<Map<String, dynamic>> doc) {
    if (!doc.exists) {
      throw const ShowServiceException(
        ShowServiceError.notFound,
        'This show no longer exists.',
      );
    }
    final show = ShowModel.fromFirestore(doc);
    if (show.status != ShowStatus.active) {
      throw const ShowServiceException(
        ShowServiceError.showNotActive,
        'This show is no longer active.',
      );
    }
    return show;
  }

  Map<String, dynamic> _newSlotData(SlotModel slot) => {
    'label': slot.label.trim(),
    'startAt': Timestamp.fromDate(slot.startAt),
    'totalSeats': StadiumLimits.totalSeats,
    'bookedSeats': const <int>[],
    'totalBooked': 0,
    'status': SlotStatus.available,
  };

  void _validateShowFields(ShowModel show) {
    final title = show.title.trim();
    final description = show.description.trim();

    if (show.id.trim().isEmpty) {
      throw const ShowServiceException(
        ShowServiceError.invalidData,
        'Show ID is required.',
      );
    }
    if (title.isEmpty || title.length > StadiumLimits.maxTitleLength) {
      throw const ShowServiceException(
        ShowServiceError.invalidData,
        'Title is required (max ${StadiumLimits.maxTitleLength} characters).',
      );
    }
    if (description.isEmpty ||
        description.length > StadiumLimits.maxDescriptionLength) {
      throw const ShowServiceException(
        ShowServiceError.invalidData,
        'Description is required '
        '(max ${StadiumLimits.maxDescriptionLength} characters).',
      );
    }
  }

  void _validateImage(String imageBase64, {required bool required}) {
    if (required && imageBase64.isEmpty) {
      throw const ShowServiceException(
        ShowServiceError.imageRequired,
        'Please choose an image for the show.',
      );
    }
    if (imageBase64.length > StadiumLimits.maxImageBase64Bytes) {
      throw const ShowServiceException(
        ShowServiceError.imageTooLarge,
        'The image is larger than 700 KB after compression. '
        'Please choose a smaller image.',
      );
    }
  }

  void _validateSlotLabel(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty || trimmed.length > StadiumLimits.maxSlotLabelLength) {
      throw const ShowServiceException(
        ShowServiceError.invalidData,
        'Slot label is required '
        '(max ${StadiumLimits.maxSlotLabelLength} characters).',
      );
    }
  }

  void _validateNewSlot(SlotModel slot) {
    if (!StadiumLimits.isValidSlotId(slot.id)) {
      throw const ShowServiceException(
        ShowServiceError.slotLimitReached,
        'Slot IDs must be slot-1 through slot-5.',
      );
    }
    _validateSlotLabel(slot.label);

    if (slot.totalSeats != StadiumLimits.totalSeats ||
        slot.bookedSeats.isNotEmpty ||
        slot.totalBooked != 0 ||
        slot.status != SlotStatus.available) {
      throw const ShowServiceException(
        ShowServiceError.invalidData,
        'A new slot must start empty with exactly 47 available seats.',
      );
    }
  }

  void _ensureSameDay(DateTime startAt, DateTime showDate) {
    if (!isSameDay(startAt, showDate)) {
      throw const ShowServiceException(
        ShowServiceError.slotOutsideShowDate,
        'The slot time must be on the same day as the show.',
      );
    }
  }

  void _ensureWriteLimit(int writes) {
    if (writes > StadiumLimits.maxBatchWrites) {
      throw const ShowServiceException(
        ShowServiceError.tooManyWrites,
        'Too many documents to write in one operation.',
      );
    }
  }

  void _ensureDocumentSize(String path, Map<String, dynamic> data) {
    // Keep a small safety margin below the hard 1 MiB limit.
    const limit = StadiumLimits.maxDocumentBytes - 1024;
    if (FirestoreDocumentSize.estimate(path, data) > limit) {
      throw const ShowServiceException(
        ShowServiceError.documentTooLarge,
        'The show is too large to save (1 MiB limit). '
        'Use a smaller image or a shorter description.',
      );
    }
  }

  static const List<String> _legacyShowFields = [
    'imageUrl',
    'imageStoragePath',
  ];
}
