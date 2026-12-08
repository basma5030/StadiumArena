import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../booking/booking_screen.dart';
import '../widgets/show_image.dart';
import 'show_details_screen.dart';

class ShowsListScreen extends StatefulWidget {
  const ShowsListScreen({
    super.key,
    this.showService,
    this.bookingService,
    this.userId,
    this.enableBooking = true,
  });

  final ShowService? showService;
  final BookingService? bookingService;
  final String? userId;
  final bool enableBooking;

  @override
  State<ShowsListScreen> createState() => _ShowsListScreenState();
}

class _ShowsListScreenState extends State<ShowsListScreen> {
  late final ShowService _service;
  late final Stream<List<ShowModel>> _showsStream;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _service = widget.showService ?? ShowService();
    _showsStream = _service.watchActiveShows();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openBooking(ShowModel show, SlotModel slot) {
    if (!widget.enableBooking) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Booking is disabled while preview data is enabled.'),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingScreen(
          showId: show.id,
          slotId: slot.id,
          showTitle: show.title,
          slotLabel: slot.label,
          userId: widget.userId,
          bookingService: widget.bookingService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shows'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                hintText: 'Search shows...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<ShowModel>>(
              stream: _showsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Failed to load shows.'),
                          const SizedBox(height: 12),
                          Text(
                            snapshot.error.toString(),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final shows = snapshot.data ?? const [];
                if (shows.isEmpty) {
                  return const Center(child: Text('No shows available'));
                }

                final query = ShowService.normalizeTitle(_searchQuery);
                final filteredShows = shows.where((show) {
                  final title = show.titleLowercase ??
                      ShowService.normalizeTitle(show.title);
                  return title.contains(query);
                }).toList();

                if (filteredShows.isEmpty) {
                  return const Center(
                    child: Text('No shows match your search'),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: filteredShows.length,
                  itemBuilder: (context, index) {
                    final show = filteredShows[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ShowDetailsScreen(
                                showId: show.id,
                                showService: _service,
                                onSlotSelected: _openBooking,
                              ),
                            ),
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ShowImage(
                              imageBase64: show.imageBase64,
                              height: 200,
                              width: double.infinity,
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    show.title,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(show.description),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Date: ${show.showDate.toLocal().toString().split(' ')[0]}',
                                  ),
                                  const SizedBox(height: 8),
                                  Chip(label: Text(show.status)),
                                  const SizedBox(height: 4),
                                  const Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(
                                        'View Details',
                                        style: TextStyle(
                                          color: Colors.blue,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      SizedBox(width: 6),
                                      Icon(
                                        Icons.arrow_forward,
                                        color: Colors.blue,
                                        size: 18,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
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
