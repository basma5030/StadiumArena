import 'package:cloud_firestore/cloud_firestore.dart';

class ShowModel {
  final String id;
  final String title;
  final String description;
  final String imageUrl;
  final DateTime showDate;
  final String status;
  final DateTime? createdAt;
  final String? titleLowercase;
  final String? imageStoragePath;

  const ShowModel({
    required this.id,
    required this.title,
    required this.description,
    required this.imageUrl,
    required this.showDate,
    required this.status,
    this.createdAt,
    this.titleLowercase,
    this.imageStoragePath,
  });

  factory ShowModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    if (data == null) {
      throw StateError('Show document ${document.id} has no data.');
    }

    return ShowModel(
      id: document.id,
      title: data['title'] as String? ?? '',
      description: data['description'] as String? ?? '',
      imageUrl: data['imageUrl'] as String? ?? '',
      showDate: _readDate(data['showDate'], 'showDate'),
      status: data['status'] as String? ?? '',
      createdAt: _readOptionalDate(data['createdAt']),
      titleLowercase: data['titleLowercase'] as String?,
      imageStoragePath: data['imageStoragePath'] as String?,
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
      'imageUrl': imageUrl,
      'showDate': Timestamp.fromDate(showDate),
      'status': status,
      if (createdAt != null)
        'createdAt': Timestamp.fromDate(createdAt!),
      if (titleLowercase != null)
        'titleLowercase': titleLowercase,
      if (imageStoragePath != null)
        'imageStoragePath': imageStoragePath,
    };
  }
}
