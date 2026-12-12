import 'package:customer_app/Cubits/notification/notification_cubit.dart';
import 'package:customer_app/Repos/notification_repository.dart';
import 'package:customer_app/screens/customer_notifications_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'shows the empty state when the customer has no saved notifications',
    (tester) async {
      final firestore = FakeFirebaseFirestore();

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => NotificationCubit(
            NotificationRepository(firestore: firestore),
            foregroundMessages: const Stream.empty(),
          ),
          child: MaterialApp(
            home: CustomerNotificationsScreen(
              userId: 'customer-1',
              onOpen: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('No saved notifications yet.'), findsOneWidget);
    },
  );
}
