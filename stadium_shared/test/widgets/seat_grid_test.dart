import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

Color seatColor(WidgetTester tester, int seat) =>
    tester.widget<Material>(find.byKey(ValueKey('seat-$seat'))).color!;

Future<void> pumpGrid(WidgetTester tester, Widget grid) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: grid))));

void main() {
  testWidgets('uses a non-scrollable GridView with eight seats per row', (
    tester,
  ) async {
    await pumpGrid(tester, const SeatGrid(bookedSeats: []));

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;

    expect(delegate.crossAxisCount, 8);
    expect(grid.shrinkWrap, isTrue);
    expect(grid.physics, isA<NeverScrollableScrollPhysics>());
  });

  testWidgets('shows 47 numbered cinema-style seats with the right colors', (
    tester,
  ) async {
    await pumpGrid(
      tester,
      const SeatGrid(bookedSeats: [1, 2], selectedSeats: {5}),
    );

    for (var seat = 1; seat <= 47; seat++) {
      expect(find.byKey(ValueKey('seat-$seat')), findsOneWidget);
      expect(find.text('$seat'), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('seat-48')), findsNothing);
    expect(find.byIcon(Icons.event_seat), findsNWidgets(47));
    expect(seatColor(tester, 1), SeatGrid.bookedColor);
    expect(seatColor(tester, 5), SeatGrid.selectedColor);
    expect(seatColor(tester, 10), SeatGrid.availableColor);
  });

  testWidgets('only booked seats can be highlighted as owned', (tester) async {
    await pumpGrid(
      tester,
      const SeatGrid(
        bookedSeats: [4],
        ownBookedSeats: {4, 5},
      ),
    );

    expect(seatColor(tester, 4), SeatGrid.ownBookedColor);
    expect(seatColor(tester, 5), SeatGrid.availableColor);
  });

  testWidgets('fits the 47-seat grid in a narrow 328dp content area', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(328, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpGrid(tester, const SeatGrid(bookedSeats: []));

    expect(find.byType(GridView), findsOneWidget);
    expect(find.byKey(const ValueKey('seat-47')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final chair = tester.widget<Icon>(find.byIcon(Icons.event_seat).first);
    expect(chair.size, 32);
  });

  testWidgets('booked seats cannot be tapped', (tester) async {
    final tapped = <int>[];
    await pumpGrid(
      tester,
      SeatGrid(bookedSeats: const [3], onSeatTap: tapped.add),
    );

    await tester.tap(find.text('3'));
    await tester.tap(find.text('4'));

    expect(tapped, [4]);
  });

  testWidgets('readOnly grid ignores taps', (tester) async {
    final tapped = <int>[];
    await pumpGrid(
      tester,
      SeatGrid(bookedSeats: const [], onSeatTap: tapped.add, readOnly: true),
    );

    await tester.tap(find.text('4'));

    expect(tapped, isEmpty);
  });

  testWidgets('disabled grid ignores taps', (tester) async {
    final tapped = <int>[];
    await pumpGrid(
      tester,
      SeatGrid(bookedSeats: const [], onSeatTap: tapped.add, enabled: false),
    );

    await tester.tap(find.text('4'));

    expect(tapped, isEmpty);
  });
}
