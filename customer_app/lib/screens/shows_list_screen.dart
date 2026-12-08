
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';
import 'show_details_screen.dart';

class ShowsListScreen extends StatefulWidget {
  final ShowService? showService;

  const ShowsListScreen({super.key, this.showService});

  @override
  State<ShowsListScreen> createState() =>
      _ShowsListScreenState();
}

class _ShowsListScreenState extends State<ShowsListScreen> {
  late final ShowService _service;
  late final Stream<List<ShowModel>> _showsStream;

  final TextEditingController _searchController =
  TextEditingController();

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
          // Search bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
              decoration: InputDecoration(
                hintText: 'Search shows...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                    });
                  },
                )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          // Shows list
          Expanded(
            child: StreamBuilder<List<ShowModel>>(
              stream: _showsStream,
              builder: (context, snapshot) {
                // Loading
                if (snapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                // Error
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Failed to load shows'),
                  );
                }

                final shows = snapshot.data ?? [];

                // Empty
                if (shows.isEmpty) {
                  return const Center(
                    child: Text('No shows available'),
                  );
                }

                // Search filtering
                final query = _searchQuery.trim().toLowerCase();

                final filteredShows = shows.where((show) {
                  final title = show.titleLowercase ??
                      show.title.toLowerCase();

                  return title.contains(query);
                }).toList();

                // No matches
                if (filteredShows.isEmpty) {
                  return const Center(
                    child: Text('No shows match your search'),
                  );
                }

                // Display shows
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: filteredShows.length,
                  itemBuilder: (context, index) {
                    final show = filteredShows[index];

                    return Card(
                      margin: const EdgeInsets.only(
                        bottom: 16,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ShowDetailsScreen(
                                    showId: show.id,
                                    showService: _service,

                                    // Booking handoff
                                    onSlotSelected: (selectedShow, selectedSlot) {
                                      final showId = selectedShow.id;
                                      final slotId = selectedSlot.id;

                                      // Member 4 / Member 5 integration
                                      debugPrint('Show ID: $showId');
                                      debugPrint('Slot ID: $slotId');

                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Selected ${selectedSlot.label}',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                            ),
                          );
                        },

                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            show.imageUrl.trim().isEmpty
                                ? const SizedBox(
                                    height: 200,
                                    child: Center(
                                      child: Icon(
                                        Icons.image_not_supported,
                                      ),
                                    ),
                                  )
                                : Image.network(
                                    show.imageUrl,
                                    height: 200,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const SizedBox(
                                      height: 200,
                                      child: Center(
                                        child: Icon(
                                          Icons.image_not_supported,
                                        ),
                                      ),
                                    ),
                                  ),

                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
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

                                  Chip(
                                    label: Text(show.status),
                                  ),

                                  const SizedBox(height: 4),

                                  const Row(
                                    mainAxisAlignment:
                                    MainAxisAlignment.end,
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
