import 'package:stadium_shared/stadium_shared.dart';

class MockShowService implements ShowService {
  static final List<ShowModel> _mockShows = [
    ShowModel(
      id: 'demo-show-1',
      title: 'Champions Cup Final',
      description: 'Final match under the stadium lights.',
      imageUrl: 'https://images.pexels.com/photos/36606989/pexels-photo-36606989.jpeg',
      showDate: DateTime(2026, 12, 12),
      status: ShowStatus.active,
      titleLowercase: 'champions cup final',
      createdAt: DateTime(2026, 12, 5),
    ),
    ShowModel(
      id: 'demo-show-2',
      title: 'City Derby Night',
      description: 'Local rivals clash at Stadium Arena.',
      imageUrl: 'https://images.pexels.com/photos/33921137/pexels-photo-33921137.jpeg',
      showDate: DateTime(2026, 12, 15),
      status: ShowStatus.active,
      titleLowercase: 'city derby night',
      createdAt: DateTime(2026, 12, 4),
    ),
    ShowModel(
      id: 'demo-show-3',
      title: 'Super League Clash',
      description: 'Evening match with top contenders.',
      imageUrl: 'https://images.pexels.com/photos/17647409/pexels-photo-17647409.jpeg',
      showDate: DateTime(2026, 12, 19),
      status: ShowStatus.active,
      titleLowercase: 'super league clash',
      createdAt: DateTime(2026, 12, 3),
    ),
  ];

  static final Map<String, List<SlotModel>> _mockSlotsByShow = {
    'demo-show-1': [
      SlotModel(
        id: 'slot-1',
        label: '4:00 PM',
        startAt: DateTime(2026, 12, 12, 16, 0),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [1, 2, 5],
        totalBooked: 3,
        status: SlotStatus.available,
      ),
      SlotModel(
        id: 'slot-2',
        label: '7:00 PM',
        startAt: DateTime(2026, 12, 12, 19, 0),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: List<int>.generate(47, (i) => i + 1),
        totalBooked: 47,
        status: SlotStatus.full,
      ),
      SlotModel(
        id: 'slot-3',
        label: '9:00 PM',
        startAt: DateTime(2026, 12, 12, 21, 0),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [],
        totalBooked: 0,
        status: SlotStatus.cancelled,
      ),
    ],
    'demo-show-2': [
      SlotModel(
        id: 'slot-1',
        label: '5:00 PM',
        startAt: DateTime(2026, 12, 15, 17, 0),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [10, 11],
        totalBooked: 2,
        status: SlotStatus.available,
      ),
      SlotModel(
        id: 'slot-2',
        label: '8:00 PM',
        startAt: DateTime(2026, 12, 15, 20, 0),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [],
        totalBooked: 0,
        status: SlotStatus.available,
      ),
    ],
    'demo-show-3': [
      SlotModel(
        id: 'slot-1',
        label: '6:00 PM',
        startAt: DateTime(2026, 12, 19, 18, 0),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [4, 7, 8, 9],
        totalBooked: 4,
        status: SlotStatus.available,
      ),
    ],
  };

  @override
  Stream<List<ShowModel>> watchActiveShows() {
    return Stream.value(
      _mockShows
          .where((show) => show.status == ShowStatus.active)
          .toList(),
    );
  }

  @override
  Future<ShowModel?> getShow(String showId) async {
    for (final show in _mockShows) {
      if (show.id == showId) return show;
    }
    return null;
  }

  @override
  Stream<List<SlotModel>> watchSlots(String showId) {
    return Stream.value(_mockSlotsByShow[showId] ?? const []);
  }

  @override
  Future<void> createShow({
    required ShowModel show,
    required List<SlotModel> slots,
  }) {
    throw UnimplementedError('MockShowService is read-only.');
  }

  @override
  Future<void> updateShow(ShowModel show) {
    throw UnimplementedError('MockShowService is read-only.');
  }

  @override
  Future<void> deleteShow(String showId) {
    throw UnimplementedError('MockShowService is read-only.');
  }

  @override
  Future<void> addSlot({required String showId, required SlotModel slot}) {
    throw UnimplementedError('MockShowService is read-only.');
  }

  @override
  Future<void> updateSlot({required String showId, required SlotModel slot}) {
    throw UnimplementedError('MockShowService is read-only.');
  }

  @override
  Future<void> deleteSlot({required String showId, required String slotId}) {
    throw UnimplementedError('MockShowService is read-only.');
  }
}
