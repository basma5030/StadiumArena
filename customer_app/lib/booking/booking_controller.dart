import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:stadium_shared/stadium_shared.dart';

enum BookingLoadStatus { loading, ready, error }

/// State of the booking screen for one slot (Member 5).
///
/// * listens to the slot in real time ([BookingService.watchSlot]);
/// * keeps the current user's selection, dropping any seat that someone
///   else books meanwhile;
/// * submits the booking transaction once, with an idempotent booking ID.
class BookingController extends ChangeNotifier {
  BookingController({
    required BookingService service,
    required this.showId,
    required this.slotId,
    required this.userId,
  }) : _service = service {
    _listen();
  }

  final BookingService _service;
  final String showId;
  final String slotId;
  final String userId;

  StreamSubscription<SlotModel>? _subscription;

  BookingLoadStatus _status = BookingLoadStatus.loading;
  SlotModel? _slot;
  Object? _loadError;
  final Set<int> _selected = {};
  bool _submitting = false;

  /// ID reused when the same request is retried after a network error, so a
  /// retry never books twice. Cleared when the selection changes.
  String? _pendingBookingId;

  /// One-shot message for the UI (e.g. seats taken by someone else).
  String? _notice;

  BookingLoadStatus get status => _status;
  SlotModel? get slot => _slot;
  Object? get loadError => _loadError;
  Set<int> get selectedSeats => Set.unmodifiable(_selected);
  bool get submitting => _submitting;

  bool get isBookable =>
      _slot != null &&
      ShowService.isSlotUpcoming(_slot!) &&
      _slot!.status != SlotStatus.cancelled &&
      _slot!.totalBooked < StadiumLimits.totalSeats;

  bool get canConfirm => isBookable && _selected.isNotEmpty && !_submitting;

  /// Returns the pending notice once, then clears it.
  String? takeNotice() {
    final notice = _notice;
    _notice = null;
    return notice;
  }

  void _listen() {
    _subscription?.cancel();
    _status = BookingLoadStatus.loading;
    _loadError = null;
    notifyListeners();

    _subscription = _service
        .watchSlot(showId, slotId)
        .listen(
          (slot) {
            _slot = slot;
            _status = BookingLoadStatus.ready;
            _loadError = null;

            // Someone else booked a seat we had selected: drop it.
            final lost = _selected.intersection(slot.bookedSeats.toSet());
            if (lost.isNotEmpty && !_submitting) {
              _selected.removeAll(lost);
              _pendingBookingId = null;
              _notice = _seatsLostMessage(lost.toList()..sort());
            }
            notifyListeners();
          },
          onError: (Object error) {
            _loadError = error;
            _status = BookingLoadStatus.error;
            notifyListeners();
          },
        );
  }

  void retry() => _listen();

  void toggleSeat(int seat) {
    if (!isBookable || _submitting) return;
    if (_slot!.bookedSeats.contains(seat)) return;

    if (!_selected.remove(seat)) _selected.add(seat);
    _pendingBookingId = null;
    notifyListeners();
  }

  void clearSelection() {
    _selected.clear();
    _pendingBookingId = null;
    notifyListeners();
  }

  /// Books the selected seats. Returns the booking on success, `null` when
  /// the booking failed (the reason is in [takeNotice]).
  Future<BookingModel?> confirm() async {
    if (_submitting) return null;
    if (!isBookable) {
      _notice = 'This slot is no longer available for booking.';
      return null;
    }
    if (_selected.isEmpty) {
      _notice = 'Please select at least one available seat.';
      return null;
    }

    _submitting = true;
    _pendingBookingId ??= _service.newBookingId();
    notifyListeners();

    try {
      final booking = await _service.bookSeats(
        showId: showId,
        slotId: slotId,
        userId: userId,
        seats: _selected.toList(),
        bookingId: _pendingBookingId,
      );
      _selected.clear();
      _pendingBookingId = null;
      _notice =
          'Booking confirmed: seat${booking.seatCount == 1 ? '' : 's'} '
          '${booking.seats.join(', ')}.';
      return booking;
    } on SeatsTakenException catch (error) {
      _selected.removeAll(error.takenSeats);
      _pendingBookingId = null;
      _notice = '${error.message} Please choose other seats.';
      return null;
    } on BookingException catch (error) {
      _pendingBookingId = null;
      _notice = error.message;
      return null;
    } on FirebaseException catch (error) {
      debugPrint('BookingController: ${error.code}: ${error.message}');
      if (error.code == 'permission-denied') {
        _pendingBookingId = null;
        _notice = 'Booking rejected by the security rules (permission-denied).';
      } else {
        // Network or temporary error: keep _pendingBookingId so a retry of
        // the same selection cannot create a second booking.
        _notice = 'Could not complete the booking (${error.code}). '
            'Please try again.';
      }
      return null;
    } catch (error) {
      debugPrint('BookingController: unexpected error: $error');
      _notice = 'Could not complete the booking: $error';
      return null;
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }

  String _seatsLostMessage(List<int> seats) => seats.length == 1
      ? 'Seat ${seats.first} was just booked by someone else.'
      : 'Seats ${seats.join(', ')} were just booked by someone else.';

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
