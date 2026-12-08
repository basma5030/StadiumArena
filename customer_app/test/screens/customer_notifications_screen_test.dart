import 'package:customer_app/screens/customer_notifications_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'explains that server notifications are unavailable on the Spark setup',
    (tester) async {
      final firestore = FakeFirebaseFirestore();

      await tester.pumpWidget(
        MaterialApp(
          home: CustomerNotificationsScreen(
            userId: 'customer-1',
            onOpen: (_) {},
            firestore: firestore,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.textContaining('Automatic show and booking update notifications'),
        findsOneWidget,
      );
      expect(find.text('No saved notifications yet.'), findsOneWidget);
    },
  );
}
