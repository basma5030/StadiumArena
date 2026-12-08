import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

class CustomerNotificationsScreen extends StatelessWidget {
  const CustomerNotificationsScreen({
    super.key,
    required this.userId,
    required this.onOpen,
    this.firestore,
  });

  final String userId;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final FirebaseFirestore? firestore;

  @override
  Widget build(BuildContext context) {
    final database = firestore ?? FirebaseFirestore.instance;
    final stream = database
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () async {
              final snapshot = await database
                  .collection('users')
                  .doc(userId)
                  .collection('notifications')
                  .where('isRead', isEqualTo: false)
                  .get();
              final batch = database.batch();
              for (final doc in snapshot.docs) {
                batch.update(doc.reference, {'isRead': true});
              }
              if (snapshot.docs.isNotEmpty) await batch.commit();
            },
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade700),
            ),
            child: const Text(
              'Automatic show and booking update notifications are currently '
              'unavailable. The server notification functions have not been '
              'deployed, so new vendor changes will not appear here yet.',
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Could not load saved notifications.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.notifications_none, size: 52),
                        SizedBox(height: 12),
                        Text('No saved notifications yet.'),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final isRead = data['isRead'] == true;
                    final title = data['title']?.toString() ?? 'Stadium Arena';
                    final body = data['body']?.toString() ?? '';
                    return ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.notifications_outlined),
                      ),
                      title: Text(
                        title,
                        style: TextStyle(
                          fontWeight:
                              isRead ? FontWeight.normal : FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(body),
                      trailing: isRead
                          ? null
                          : const Icon(
                              Icons.circle,
                              size: 10,
                              color: Colors.blue,
                            ),
                      onTap: () async {
                        if (!isRead) {
                          await doc.reference.update({'isRead': true});
                        }
                        onOpen(data);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
