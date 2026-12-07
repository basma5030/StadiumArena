import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the last `totalBooked` the vendor was told about, per slot
/// ("showId/slotId"). Persisting it lets the app notify about bookings that
/// happened while it was not running, as soon as it starts again.
abstract class BookingTotalsStore {
  int? read(String key);
  Future<void> write(String key, int total);
  Future<void> removeWhere(bool Function(String key) test);
}

/// In-memory store (tests, or when persistence is not needed).
class MemoryBookingTotalsStore implements BookingTotalsStore {
  MemoryBookingTotalsStore([Map<String, int>? initial])
    : _totals = {...?initial};

  final Map<String, int> _totals;

  @override
  int? read(String key) => _totals[key];

  @override
  Future<void> write(String key, int total) async => _totals[key] = total;

  @override
  Future<void> removeWhere(bool Function(String key) test) async =>
      _totals.removeWhere((key, _) => test(key));
}

/// Persistent store backed by SharedPreferences (survives app restarts).
class PrefsBookingTotalsStore implements BookingTotalsStore {
  PrefsBookingTotalsStore._(this._prefs, this._totals);

  static const String _prefsKey = 'vendor_booking_totals_v1';

  final SharedPreferences _prefs;
  final Map<String, int> _totals;

  static Future<PrefsBookingTotalsStore> open() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // pick up values written by the other isolate
    final totals = <String, int>{};
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        decoded.forEach((key, value) {
          if (value is num) totals[key] = value.toInt();
        });
      } on FormatException {
        // Corrupt value: start fresh.
      }
    }
    return PrefsBookingTotalsStore._(prefs, totals);
  }

  @override
  int? read(String key) => _totals[key];

  @override
  Future<void> write(String key, int total) async {
    _totals[key] = total;
    await _save();
  }

  @override
  Future<void> removeWhere(bool Function(String key) test) async {
    final before = _totals.length;
    _totals.removeWhere((key, _) => test(key));
    if (_totals.length != before) await _save();
  }

  Future<void> _save() => _prefs.setString(_prefsKey, jsonEncode(_totals));
}
