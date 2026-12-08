import 'package:customer_app/services/mock_show_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final service = MockShowService();

  test('returns active shows and searches titles case-insensitively', () async {
    final shows = await service.watchActiveShows().first;
    expect(shows, isNotEmpty);
    expect(shows.every((show) => show.status == 'active'), isTrue);

    final results = await service.searchShows('DERBY');
    expect(results.map((show) => show.id), contains('demo-show-2'));
  });

  test('returns slots for a known show and an empty list for an unknown one', () async {
    expect(await service.watchSlots('demo-show-1').first, isNotEmpty);
    expect(await service.watchSlots('missing').first, isEmpty);
  });
}
