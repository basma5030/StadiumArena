import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Estimates the stored size of a Firestore document, following
/// https://firebase.google.com/docs/firestore/storage-size
///
/// Used to make sure a show document (which embeds a Base64 image) stays
/// below the 1 MiB Firestore limit *before* it is written.
class FirestoreDocumentSize {
  const FirestoreDocumentSize._();

  /// [path] is the document path, e.g. `shows/abc`.
  static int estimate(String path, Map<String, dynamic> data) {
    return _documentNameSize(path) + _mapSize(data) + 32;
  }

  static int _documentNameSize(String path) {
    final segments = path.split('/').where((s) => s.isNotEmpty);
    var size = 16;
    for (final segment in segments) {
      size += utf8.encode(segment).length + 1;
    }
    return size;
  }

  static int _mapSize(Map<dynamic, dynamic> map) {
    var size = 0;
    map.forEach((key, value) {
      size += utf8.encode(key.toString()).length + 1;
      size += _valueSize(value);
    });
    return size;
  }

  static int _valueSize(Object? value) {
    if (value == null) return 1;
    if (value is bool) return 1;
    if (value is num) return 8;
    if (value is String) return utf8.encode(value).length + 1;
    if (value is Timestamp || value is DateTime) return 8;
    if (value is GeoPoint) return 16;
    if (value is DocumentReference) return _documentNameSize(value.path);
    if (value is List) {
      return value.fold<int>(0, (sum, item) => sum + _valueSize(item));
    }
    if (value is Map) return _mapSize(value);
    // FieldValue sentinels (serverTimestamp, delete, ...) — assume a
    // timestamp-sized value, which is the largest they resolve to here.
    return 8;
  }
}
