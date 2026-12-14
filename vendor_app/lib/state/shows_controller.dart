import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:stadium_shared/stadium_shared.dart';

enum LoadStatus { loading, ready, error }

/// App-wide state for the vendor's list of active shows and show CRUD.
/// Widgets never talk to Firestore directly; they go through this class.
class ShowsController extends ChangeNotifier {
  ShowsController(this._service) {
    _listen();
  }

  final ShowService _service;
  StreamSubscription<List<ShowModel>>? _subscription;

  LoadStatus _status = LoadStatus.loading;
  List<ShowModel> _shows = const [];
  Object? _error;

  LoadStatus get status => _status;
  List<ShowModel> get shows => _shows;
  Object? get error => _error;

  ShowModel? showById(String id) {
    for (final show in _shows) {
      if (show.id == id) return show;
    }
    return null;
  }

  void _listen() {
    _subscription?.cancel();
    _status = LoadStatus.loading;
    _error = null;
    notifyListeners();

    _subscription = _service.watchVendorShows().listen(
      (shows) {
        _shows = shows;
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

  String newShowId() => _service.newShowId();

  Future<void> createShow(ShowModel show, {required List<SlotModel> slots}) =>
      _service.createShow(show: show, slots: slots);

  Future<void> updateShow(ShowModel show, {String editReason = ''}) =>
      _service.updateShow(show, editReason: editReason);

  Future<ShowDeletionResult> deleteShow(String showId) =>
      _service.deleteShow(showId);

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
