import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'shows_controller.dart';

/// Live slots of one show plus slot CRUD for the vendor.
class SlotsController extends ChangeNotifier {
  SlotsController(this._service, this.showId) {
    _listen();
  }

  final ShowService _service;
  final String showId;
  StreamSubscription<List<SlotModel>>? _subscription;

  LoadStatus _status = LoadStatus.loading;
  List<SlotModel> _slots = const [];
  Object? _error;

  LoadStatus get status => _status;
  List<SlotModel> get slots => _slots;
  Object? get error => _error;

  bool get canAddSlot => _slots.length < StadiumLimits.maxSlotsPerShow;

  void _listen() {
    _subscription?.cancel();
    _status = LoadStatus.loading;
    _error = null;
    notifyListeners();

    _subscription = _service
        .watchSlots(showId)
        .listen(
          (slots) {
            _slots = slots;
            _status = LoadStatus.ready;
            _error = null;
            notifyListeners();
          },
          onError: (Object error) {
            _error = error;
            _status = LoadStatus.error;
            notifyListeners();
          },
        );
  }

  void retry() => _listen();

  Future<void> addSlot({required String label, required DateTime startAt}) async {
    final slotId = await _service.nextAvailableSlotId(showId);
    await _service.addSlot(
      showId: showId,
      slot: SlotModel.newEmpty(
        id: slotId,
        label: label,
        startAt: startAt,
      ),
    );
  }

  Future<void> updateSlot(
    SlotModel slot, {
    required String label,
    required DateTime startAt,
  }) {
    return _service.updateSlot(
      showId: showId,
      slot: slot.copyWith(label: label, startAt: startAt),
    );
  }

  Future<void> deleteSlot(String slotId) =>
      _service.deleteSlot(showId: showId, slotId: slotId);

  Future<void> cancelSlot(String slotId) =>
      _service.cancelSlot(showId: showId, slotId: slotId);

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
