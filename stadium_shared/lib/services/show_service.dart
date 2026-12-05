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
        .map(
          (snapshot) => snapshot.docs
              .map(ShowModel.fromFirestore)
              .toList(),
        );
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
        .map(
          (snapshot) => snapshot.docs
              .map(SlotModel.fromFirestore)
              .toList(),
        );
  }
}
