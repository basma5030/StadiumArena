import 'package:cloud_firestore/cloud_firestore.dart';

/// A show (match/event) stored at `shows/{showId}`.
///
/// The image is stored inline as a compressed JPEG encoded in Base64
/// (`imageBase64`). Firebase Storage is intentionally not used.
class ShowModel {
  final String id;
  final String title;
  final String description;

  /// Compressed image encoded as Base64 (no `data:` prefix). May be empty
  /// for legacy documents created before images were required.
  final String imageBase64;

  /// Calendar day of the show. Stored as local midnight of that day.
  final DateTime showDate;
  final String status;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? titleLowercase;

  /// Number of slot documents under this show. Maintained by [ShowService]
  /// in the same transaction that creates/deletes a slot, so the 5-slot
  /// limit can also be checked by Firestore rules.
  final int slotCount;

  const ShowModel({
    required this.id,
    required this.title,
    required this.description,
    required this.imageBase64,
    required this.showDate,
    required this.status,
    this.createdAt,
    this.updatedAt,
    this.titleLowercase,
    this.slotCount = 0,
  });

  bool get hasImage => imageBase64.isNotEmpty;
  bool get isActive => status == 'active';

  factory ShowModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    if (data == null) {
      throw StateError('Show document ${document.id} has no data.');
    }

    final title = data['title'];
    if (title is! String || title.trim().isEmpty) {
      throw FormatException('Show ${document.id} has an invalid title.');
    }

    final status = data['status'];
    if (status is! String || status.isEmpty) {
      throw FormatException('Show ${document.id} has an invalid status.');
    }

    return ShowModel(
      id: document.id,
      title: title,
      description: data['description'] as String? ?? '',
      imageBase64: data['imageBase64'] as String? ?? '',
      showDate: _readDate(data['showDate'], 'showDate'),
      status: status,
      createdAt: _readOptionalDate(data['createdAt']),
      updatedAt: _readOptionalDate(data['updatedAt']),
      titleLowercase: data['titleLowercase'] as String?,
      slotCount: (data['slotCount'] as num?)?.toInt() ?? 0,
    );
  }

  static DateTime _readDate(dynamic value, String field) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;

    throw FormatException('Invalid $field value.');
  }

  static DateTime? _readOptionalDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'description': description,
      'imageBase64': imageBase64,
      'showDate': Timestamp.fromDate(showDate),
      'status': status,
      'slotCount': slotCount,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
      if (titleLowercase != null) 'titleLowercase': titleLowercase,
    };
  }

  ShowModel copyWith({
    String? id,
    String? title,
    String? description,
    String? imageBase64,
    DateTime? showDate,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? titleLowercase,
    int? slotCount,
  }) {
    return ShowModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      imageBase64: imageBase64 ?? this.imageBase64,
      showDate: showDate ?? this.showDate,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      titleLowercase: titleLowercase ?? this.titleLowercase,
      slotCount: slotCount ?? this.slotCount,
    );
  }
}
