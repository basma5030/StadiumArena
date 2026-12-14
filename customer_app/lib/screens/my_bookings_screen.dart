import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../widgets/show_image.dart';

class MyBookingsScreen extends StatelessWidget {
  const MyBookingsScreen({super.key, this.firestore, this.user});

  final FirebaseFirestore? firestore;
  final User? user;

  @override
  Widget build(BuildContext context) {
    final currentUser = user ?? FirebaseAuth.instance.currentUser;
    if (currentUser == null || currentUser.isAnonymous) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Bookings')),
        body: const Center(child: Text('Sign in to view your bookings.')),
      );
    }

    final db = firestore ?? FirebaseFirestore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('My Bookings')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db
            .collection(FirestoreCollections.bookings)
            .where('userId', isEqualTo: currentUser.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load bookings.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = [...snapshot.data!.docs];
          docs.sort((a, b) {
            final aDate = _dateValue(a.data()['createdAt']);
            final bDate = _dateValue(b.data()['createdAt']);
            return (bDate ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(aDate ?? DateTime.fromMillisecondsSinceEpoch(0));
          });

          if (docs.isEmpty) {
            return const Center(child: Text('You have no bookings yet.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _BookingCard(
              data: docs[index].data(),
              firestore: db,
            ),
          );
        },
      ),
    );
  }

  static DateTime? _dateValue(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}

class _BookingCard extends StatefulWidget {
  const _BookingCard({required this.data, required this.firestore});

  final Map<String, dynamic> data;
  final FirebaseFirestore firestore;

  @override
  State<_BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends State<_BookingCard> {
  late Future<ShowModel?> _showFuture;
  Future<DocumentSnapshot<Map<String, dynamic>>>? _slotFuture;

  String get _showId => widget.data['showId']?.toString() ?? '';
  String get _slotId => widget.data['slotId']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  @override
  void didUpdateWidget(covariant _BookingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.firestore != widget.firestore ||
        oldWidget.data['showId'] != widget.data['showId'] ||
        oldWidget.data['slotId'] != widget.data['slotId']) {
      _loadDetails();
    }
  }

  void _loadDetails() {
    _showFuture = _showId.isEmpty
        ? Future<ShowModel?>.value(null)
        : ShowService(firestore: widget.firestore).getShow(_showId);

    _slotFuture = _showId.isEmpty || _slotId.isEmpty
        ? null
        : widget.firestore
            .collection(FirestoreCollections.shows)
            .doc(_showId)
            .collection(FirestoreCollections.slots)
            .doc(_slotId)
            .get();
  }

  DateTime? _readDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final seats = (widget.data['seats'] as List? ?? const [])
        .map((seat) => seat.toString())
        .toList();
    final createdAt = _readDate(widget.data['createdAt'])?.toLocal();
    final rawStatus = widget.data['status']?.toString() ?? 'Unknown';

    return FutureBuilder<ShowModel?>(
      future: _showFuture,
      builder: (context, showSnapshot) {
        final show = showSnapshot.data;
        final snapshotShowDate = _readDate(widget.data['showDate']);
        final finalShowDate = show?.showDate ?? snapshotShowDate;

        return Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (show != null)
                ShowImage(
                  imageBase64: show.imageBase64,
                  height: 150,
                  width: double.infinity,
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      show?.title ??
                          (widget.data['showTitle']?.toString().trim().isNotEmpty == true
                              ? widget.data['showTitle'].toString()
                              : (showSnapshot.connectionState == ConnectionState.waiting
                                  ? 'Loading show...'
                                  : (_showId.isEmpty
                                      ? 'Show'
                                      : 'Show details unavailable'))),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    if (finalShowDate != null)
                      Text(
                        'Show date: '
                        '${finalShowDate.toLocal().toString().split(' ')[0]}',
                      ),
                    FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                      future: _slotFuture,
                      builder: (context, slotSnapshot) {
                        final slotData = slotSnapshot.data?.data();
                        final label = slotData?['label']?.toString() ??
                            widget.data['slotLabel']?.toString();
                        final startAt = _readDate(slotData?['startAt']) ??
                            _readDate(widget.data['slotStartAt']);
                        final time = startAt == null
                            ? null
                            : TimeOfDay.fromDateTime(startAt.toLocal())
                                .format(context);
                        final slotStatus =
                            slotData?['status']?.toString() ?? '';
                        final displayStatus = _displayStatus(
                          rawStatus: rawStatus,
                          showStatus: show?.status,
                          slotStatus: slotStatus,
                          startAt: startAt,
                        );

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Slot: ${label ?? _slotId}'
                              '${time == null ? '' : ' · $time'}',
                            ),
                            const SizedBox(height: 6),
                            Text('Seats: ${seats.join(', ')}'),
                            Text('Status: $displayStatus'),
                          ],
                        );
                      },
                    ),
                    if (createdAt != null)
                      Text(
                        'Booked: ${createdAt.year}-'
                        '${createdAt.month.toString().padLeft(2, '0')}-'
                        '${createdAt.day.toString().padLeft(2, '0')} '
                        '${createdAt.hour.toString().padLeft(2, '0')}:'
                        '${createdAt.minute.toString().padLeft(2, '0')}',
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _displayStatus({
    required String rawStatus,
    required String? showStatus,
    required String slotStatus,
    required DateTime? startAt,
  }) {
    if (rawStatus == 'cancelled' ||
        showStatus == ShowStatus.cancelled ||
        slotStatus == SlotStatus.cancelled) {
      return 'Cancelled';
    }
    if (showStatus == ShowStatus.completed) return 'Completed';
    if (startAt != null && !startAt.isAfter(DateTime.now())) {
      return 'Expired';
    }
    if (rawStatus == BookingStatus.confirmed) return 'Confirmed';
    return rawStatus;
  }
}
