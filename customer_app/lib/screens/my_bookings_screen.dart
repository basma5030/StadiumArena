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
        stream: db.collection('bookings')
            .where('userId', isEqualTo: currentUser.uid).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load bookings.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = [...snapshot.data!.docs];
          docs.sort((a, b) {
            final av = a.data()['createdAt'];
            final bv = b.data()['createdAt'];
            final ad = av is Timestamp ? av.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
            final bd = bv is Timestamp ? bv.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
            return bd.compareTo(ad);
          });
          if (docs.isEmpty) return const Center(child: Text('You have no bookings yet.'));
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _BookingCard(data: docs[index].data()),
          );
        },
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final showId = data['showId']?.toString() ?? '';
    final slotId = data['slotId']?.toString() ?? '';
    final seats = (data['seats'] as List? ?? const []).map((e) => e.toString()).toList();
    final created = data['createdAt'];
    final createdAt = created is Timestamp ? created.toDate().toLocal() : null;
    final status = data['status']?.toString() ?? 'unknown';
    return FutureBuilder<ShowModel?>(
      future: showId.isEmpty ? Future.value(null) : ShowService().getShow(showId),
      builder: (context, showSnapshot) {
        final show = showSnapshot.data;
        return Card(
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (show != null)
              ShowImage(imageBase64: show.imageBase64, height: 150, width: double.infinity),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(show?.title ?? (showId.isEmpty ? 'Show' : 'Show details unavailable'),
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                if (show != null) Text('Show date: ${show.showDate.toLocal().toString().split(' ')[0]}'),
                FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  future: slotId.isEmpty || showId.isEmpty
                      ? Future.error('Slot unavailable')
                      : FirebaseFirestore.instance.collection('shows').doc(showId)
                          .collection('slots').doc(slotId).get(),
                  builder: (context, slotSnapshot) {
                    final label = slotSnapshot.data?.data()?['label']?.toString();
                    final start = slotSnapshot.data?.data()?['startAt'];
                    final time = start is Timestamp
                        ? TimeOfDay.fromDateTime(start.toDate().toLocal()).format(context)
                        : null;
                    return Text('Slot: ${label ?? slotId}${time == null ? '' : ' · $time'}');
                  },
                ),
                const SizedBox(height: 6),
                Text('Seats: ${seats.join(', ')}'),
                Text('Status: ${status == BookingStatus.confirmed ? 'Confirmed' : status}'),
                if (createdAt != null)
                  Text('Booked: ${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')} ${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}'),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
