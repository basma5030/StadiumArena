import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'booking_notifier.dart';
import 'booking_totals_store.dart';
import 'vendor_notification_service.dart';

/// Watches every slot of every active show in real time and notifies the
/// vendor when `totalBooked` increases.
///
/// * Reads slot documents only (never the `bookings` collection).
/// * Compares with the last total the vendor was told about, kept in a
///   [BookingTotalsStore]. With the persistent store, bookings made while
///   the app was not running are notified as soon as it starts again.
/// * A slot seen for the first time is only recorded (no notification).
/// * A failed booking writes nothing, so it never notifies.
class BookingWatcher {
  BookingWatcher({
    required ShowService service,
    required BookingNotifier notifier,
    BookingTotalsStore? store,
  }) : _service = service,
       _notifier = notifier,
       _store = store ?? MemoryBookingTotalsStore();

  final ShowService _service;
  final BookingNotifier _notifier;
  final BookingTotalsStore _store;

  StreamSubscription<List<ShowModel>>? _showsSubscription;
  final Map<String, StreamSubscription<List<SlotModel>>> _slotSubscriptions = {};
  final Map<String, ShowModel> _shows = {};
  bool _firstShowsEvent = true;

  bool get isRunning => _showsSubscription != null;

  Future<void> start() async {
    if (isRunning) return;
    await _notifier.init();
    _firstShowsEvent = true;
    _showsSubscription = _service.watchActiveShows().listen(
      _onShows,
      onError: (Object error) =>
          debugPrint('BookingWatcher: shows stream error: $error'),
    );
  }

  void _onShows(List<ShowModel> shows) {
    final activeIds = shows.map((show) => show.id).toSet();

    // Forget stored totals of shows that were deleted/cancelled meanwhile.
    if (_firstShowsEvent) {
      _firstShowsEvent = false;
      unawaited(
        _store.removeWhere((key) => !activeIds.contains(key.split('/').first)),
      );
    }

    // Stop watching shows that were deleted or cancelled.
    for (final id in _slotSubscriptions.keys.toList()) {
      if (!activeIds.contains(id)) {
        _slotSubscriptions.remove(id)?.cancel();
        _shows.remove(id);
        unawaited(_store.removeWhere((key) => key.startsWith('$id/')));
      }
    }

    for (final show in shows) {
      _shows[show.id] = show; // keep the latest title
      _slotSubscriptions.putIfAbsent(
        show.id,
        () => _service
            .watchSlots(show.id)
            .listen(
              (slots) => _onSlots(show.id, slots),
              onError: (Object error) =>
                  debugPrint('BookingWatcher: slots error ${show.id}: $error'),
            ),
      );
    }
  }

  void _onSlots(String showId, List<SlotModel> slots) {
    final seen = <String>{};

    for (final slot in slots) {
      final key = '$showId/${slot.id}';
      seen.add(key);

      final previous = _store.read(key);
      if (previous == slot.totalBooked) continue;
      unawaited(_store.write(key, slot.totalBooked));

      if (previous == null) continue; // first time we see this slot
      if (slot.totalBooked <= previous) continue;

      final added = slot.totalBooked - previous;
      final showTitle = _shows[showId]?.title ?? 'Your show';
      final body =
          '${slot.label}: $added new seat${added == 1 ? '' : 's'} booked. '
          'Total booked ${slot.totalBooked}/${slot.totalSeats}.';
      unawaited(
        _notifier.showNewBooking(
          id: key.hashCode & 0x7fffffff,
          title: 'New booking: $showTitle',
          body: body,
        ),
      );
      unawaited(
        VendorNotificationService.recordLocalBooking(
          showId: showId,
          showTitle: showTitle,
          slotId: slot.id,
          slotLabel: slot.label,
          addedSeats: added,
          totalBooked: slot.totalBooked,
          totalSeats: slot.totalSeats,
        ),
      );
    }

    // Forget slots that were deleted.
    unawaited(
      _store.removeWhere(
        (key) => key.startsWith('$showId/') && !seen.contains(key),
      ),
    );
  }

  Future<void> stop() async {
    await _showsSubscription?.cancel();
    _showsSubscription = null;
    for (final subscription in _slotSubscriptions.values) {
      await subscription.cancel();
    }
    _slotSubscriptions.clear();
    _shows.clear();
  }
}
