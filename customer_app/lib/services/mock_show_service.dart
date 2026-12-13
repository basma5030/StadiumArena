import 'package:stadium_shared/stadium_shared.dart';

class MockShowService implements ShowService {
  static final List<ShowModel> _mockShows = [
    ShowModel(
      id: 'demo-show-1',
      title: 'Champions Cup Final',
      description: 'Final match under the stadium lights.',
      imageBase64: '',
      showDate: DateTime(2026, 12, 12),
      status: ShowStatus.active,
      titleLowercase: 'champions cup final',
      createdAt: DateTime(2026, 12, 5),
    ),
    ShowModel(
      id: 'demo-show-2',
      title: 'City Derby Night',
      description: 'Local rivals clash at Stadium Arena.',
      imageBase64: '',
      showDate: DateTime(2026, 12, 15),
      status: ShowStatus.active,
      titleLowercase: 'city derby night',
      createdAt: DateTime(2026, 12, 4),
    ),
    ShowModel(
      id: 'demo-show-3',
      title: 'Super League Clash',
      description: 'Evening match with top contenders.',
      imageBase64: '',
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
        startAt: DateTime(2026, 12, 12, 16),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [1, 2, 5],
        totalBooked: 3,
        status: SlotStatus.available,
      ),
      SlotModel(
        id: 'slot-2',
        label: '7:00 PM',
        startAt: DateTime(2026, 12, 12, 19),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: List<int>.generate(47, (i) => i + 1),
        totalBooked: 47,
        status: SlotStatus.full,
      ),
      SlotModel(
        id: 'slot-3',
        label: '9:00 PM',
        startAt: DateTime(2026, 12, 12, 21),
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
        startAt: DateTime(2026, 12, 15, 17),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [10, 11],
        totalBooked: 2,
        status: SlotStatus.available,
      ),
      SlotModel(
        id: 'slot-2',
        label: '8:00 PM',
        startAt: DateTime(2026, 12, 15, 20),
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
        startAt: DateTime(2026, 12, 19, 18),
        totalSeats: StadiumLimits.totalSeats,
        bookedSeats: const [4, 7, 8, 9],
        totalBooked: 4,
        status: SlotStatus.available,
      ),
    ],
  };

  @override
  String newShowId() => 'mock-${DateTime.now().microsecondsSinceEpoch}';

  @override
  Future<String> nextAvailableSlotId(String showId) async {
    final used = (_mockSlotsByShow[showId] ?? const <SlotModel>[])
        .map((slot) => slot.id)
        .toSet();
    for (final id in StadiumLimits.slotIds) {
      if (!used.contains(id)) return id;
    }
    throw const ShowServiceException(
      ShowServiceError.slotLimitReached,
      'This show already has the maximum number of slots.',
    );
  }

  @override
  Stream<List<ShowModel>> watchActiveShows() => Stream.value(
    _mockShows.where((show) => show.status == ShowStatus.active).toList(),
  );

  @override
  Stream<List<ShowModel>> watchVendorShows() => Stream.value(
    _mockShows
        .where((show) => const {
          ShowStatus.active,
          ShowStatus.cancelled,
          ShowStatus.completed,
        }.contains(show.status))
        .toList(),
  );

  @override
  Future<List<ShowModel>> searchShows(String query, {int limit = 20}) async {
    final normalized = ShowService.normalizeTitle(query);
    if (normalized.isEmpty || limit <= 0) return const [];
    return _mockShows
        .where((show) {
          final title = show.titleLowercase ??
              ShowService.normalizeTitle(show.title);
          return show.status == ShowStatus.active &&
              title.contains(normalized);
        })
        .take(limit)
        .toList();
  }

  @override
  Future<ShowModel?> getShow(String showId) async {
    for (final show in _mockShows) {
      if (show.id == showId) return show;
    }
    return null;
  }

  @override
  Stream<List<SlotModel>> watchSlots(String showId) =>
      Stream.value(_mockSlotsByShow[showId] ?? const []);

  Never _readOnly() => throw UnsupportedError(
    'MockShowService is read-only. Use Firestore to change shows or slots.',
  );

  @override
  Future<void> createShow({
    required ShowModel show,
    List<SlotModel> slots = const [],
  }) async {
    _readOnly();
  }

  @override
  Future<void> updateShow(ShowModel show, {String editReason = ''}) async {
    _readOnly();
  }

  @override
  Future<ShowDeletionResult> deleteShow(String showId) async {
    _readOnly();
  }

  @override
  Future<void> addSlot({
    required String showId,
    required SlotModel slot,
  }) async {
    _readOnly();
  }

  @override
  Future<void> updateSlot({
    required String showId,
    required SlotModel slot,
  }) async {
    _readOnly();
  }

  @override
  Future<void> deleteSlot({
    required String showId,
    required String slotId,
  }) async {
    _readOnly();
  }

  @override
  Future<void> cancelSlot({
    required String showId,
    required String slotId,
  }) async {
    _readOnly();
  }
}
