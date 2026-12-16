import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';
import 'package:vendor_app/screens/slot_seats_screen.dart';

void main() {
  testWidgets('Vendor slot view uses the same 47-seat row arrangement', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final firestore = FakeFirebaseFirestore();
    final service = ShowService(firestore: firestore);
    await service.createShow(
      show: ShowModel(
        id: 'show-1',
        title: 'Test Show',
        description: 'Test',
        imageBase64: 'aGVsbG8=',
        showDate: DateTime(2030, 12, 12),
        status: ShowStatus.active,
      ),
      slots: [
        SlotModel.newEmpty(
          id: 'slot-1',
          label: 'Evening',
          startAt: DateTime(2030, 12, 12, 19),
        ),
      ],
    );

    await tester.pumpWidget(
      Provider<ShowService>.value(
        value: service,
        child: const MaterialApp(
          home: SlotSeatsScreen(
            showId: 'show-1',
            showTitle: 'Test Show',
            slotId: 'slot-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var seat = 1; seat <= 47; seat++) {
      expect(find.byKey(ValueKey('seat-$seat')), findsOneWidget);
    }
    final left = tester.getRect(find.byKey(const ValueKey('seat-4')));
    final right = tester.getRect(find.byKey(const ValueKey('seat-5')));
    expect(right.left - left.right, greaterThan(10));

    final finalLeft = tester.getRect(find.byKey(const ValueKey('seat-41')));
    final finalRight = tester.getRect(find.byKey(const ValueKey('seat-42')));
    expect((finalRight.left - finalLeft.right).abs(), lessThan(0.1));
    expect(tester.takeException(), isNull);
  });
}
