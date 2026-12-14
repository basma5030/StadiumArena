import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:stadium_shared/stadium_shared.dart';
import 'package:vendor_app/app.dart';
import 'package:vendor_app/notifications/vendor_notification_service.dart';
import 'package:vendor_app/services/show_image_service.dart';
import 'package:vendor_app/screens/slot_form_dialog.dart';

void main() {
  group('moveSlotFormResultToDate', () {
    test('moves a slot to the selected show day and preserves its time', () {
      final slot = SlotFormResult('Evening', DateTime(2026, 12, 12, 19, 30));

      final moved = moveSlotFormResultToDate(slot, DateTime(2026, 12, 20));

      expect(moved.label, 'Evening');
      expect(moved.startAt, DateTime(2026, 12, 20, 19, 30));
    });
  });

  group('Vendor app', () {
    testWidgets('opens directly on the shows list (no login)', (tester) async {
      final firestore = FakeFirebaseFirestore();
      await tester.pumpWidget(
        VendorApp(
          showService: ShowService(firestore: firestore),
          notificationService: VendorNotificationService(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My shows'), findsOneWidget);
      expect(find.textContaining('No shows yet'), findsOneWidget);
      expect(find.text('Add show'), findsOneWidget);
    });

    testWidgets('lists cancelled shows in the Closed filter', (tester) async {
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('shows').doc('cancelled-show').set({
        'title': 'Cancelled Derby',
        'description': 'Cancelled event',
        'imageBase64': '',
        'showDate': DateTime(2030, 12, 12),
        'status': ShowStatus.cancelled,
        'titleLowercase': 'cancelled derby',
        'slotCount': 1,
        'createdAt': DateTime(2026, 12, 3),
      });

      await tester.pumpWidget(
        VendorApp(
          showService: ShowService(firestore: firestore),
          notificationService: VendorNotificationService(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cancelled Derby'), findsOneWidget);
      await tester.tap(find.text('Closed').first);
      await tester.pumpAndSettle();
      expect(find.text('Cancelled Derby'), findsOneWidget);
      expect(find.text('Closed'), findsWidgets);
    });

    testWidgets('lists active shows from Firestore', (tester) async {
      final firestore = FakeFirebaseFirestore();
      final service = ShowService(firestore: firestore);
      await service.createShow(
        show: ShowModel(
          id: 'show-1',
          title: 'Derby Night',
          description: 'Big match',
          imageBase64: 'aGVsbG8=',
          showDate: DateTime(2026, 12, 12),
          status: ShowStatus.active,
        ),
        slots: [
          SlotModel.newEmpty(
            id: 'slot-1',
            label: 'Evening',
            startAt: DateTime(2026, 12, 12, 19),
          ),
        ],
      );

      await tester.pumpWidget(
        VendorApp(
          showService: service,
          notificationService: VendorNotificationService(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Derby Night'), findsOneWidget);
      expect(find.textContaining('1/5 slots'), findsOneWidget);
    });
  });

  group('compressImageToBase64', () {
    test('keeps a small JPEG unchanged', () {
      final small = img.Image(width: 50, height: 50);
      final jpg = Uint8List.fromList(img.encodeJpg(small));

      expect(compressImageToBase64(jpg), base64Encode(jpg));
    });

    test('shrinks a large noisy PNG below 700 KB', () {
      final big = img.Image(width: 1600, height: 1600);
      var seed = 7;
      for (final pixel in big) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        pixel
          ..r = seed & 0xff
          ..g = (seed >> 8) & 0xff
          ..b = (seed >> 16) & 0xff;
      }
      final png = Uint8List.fromList(img.encodePng(big));

      final result = compressImageToBase64(png);

      expect(
        result.length,
        lessThanOrEqualTo(StadiumLimits.maxImageBase64Bytes),
      );
      expect(img.decodeJpg(base64Decode(result)), isNotNull);
    });

    test('rejects bytes that are not an image', () {
      expect(
        () => compressImageToBase64(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<ImageProcessingException>()),
      );
    });
  });
}
