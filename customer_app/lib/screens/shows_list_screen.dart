import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../booking/booking_screen.dart';
import '../services/auth_service.dart';
import '../services/customer_notification_service.dart';
import '../widgets/show_image.dart';
import 'customer_notification_details_screen.dart';
import 'customer_notifications_screen.dart';
import 'show_details_screen.dart';
import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

class ShowsListScreen extends StatefulWidget {
  const ShowsListScreen({
    super.key,
    this.showService,
    this.bookingService,
    this.userId,
    this.authService,
    this.notificationService,
    this.enableBooking = true,
  });

  final ShowService? showService;
  final BookingService? bookingService;
  final String? userId;
  final AuthService? authService;
  final CustomerNotificationService? notificationService;
  final bool enableBooking;

  @override
  State<ShowsListScreen> createState() => _ShowsListScreenState();
}

class _ShowsListScreenState extends State<ShowsListScreen> {
  late final ShowService _service;
  late final Stream<List<ShowModel>> _showsStream;
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<User?>? _authSubscription;
  User? _currentUser;
  bool _signingOut = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _service = widget.showService ?? ShowService();
    _showsStream = _service.watchActiveShows();
    _currentUser = widget.authService?.currentUser;
    _authSubscription = widget.authService?.authStateChanges.listen((user) {
      if (mounted) setState(() => _currentUser = user);
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openSignIn() async {
    final authService = widget.authService;
    if (authService == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => SignInScreen(authService: authService)),
    );
    if (mounted) setState(() => _currentUser = authService.currentUser);
  }

  Future<void> _openSignUp() async {
    final authService = widget.authService;
    if (authService == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => SignUpScreen(authService: authService)),
    );
    if (mounted) setState(() => _currentUser = authService.currentUser);
  }

  Future<void> _openNotification(Map<String, dynamic> data) async {
    final notificationId = data['notificationId']?.toString() ?? '';
    final user = _currentUser;
    if (notificationId.isNotEmpty && user != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('notifications')
            .doc(notificationId)
            .update({'isRead': true});
      } catch (_) {
        // The push may not have a matching inbox document (for example, an
        // older notification). Navigation should still work in that case.
      }
    }

    if (!mounted) return;
    final route = data['route']?.toString() ?? '';
    final showId = data['showId']?.toString() ?? '';
    if (route == 'show_details' && showId.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ShowDetailsScreen(
            showId: showId,
            showService: _service,
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerNotificationDetailsScreen(
          title: data['title']?.toString() ?? 'Stadium Arena',
          body: data['body']?.toString() ?? 'You have a show update.',
        ),
      ),
    );
  }

  Widget _notificationsAction() {
    final user = _currentUser;
    if (user == null) return const SizedBox.shrink();
    final notifications = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('notifications');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: notifications.where('isRead', isEqualTo: false).snapshots(),
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.length ?? 0;
        return IconButton(
          tooltip: 'Notifications',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CustomerNotificationsScreen(
                userId: user.uid,
                onOpen: _openNotification,
              ),
            ),
          ),
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text('$count'),
            child: const Icon(Icons.notifications_outlined),
          ),
        );
      },
    );
  }

  Future<void> _signOut() async {
    final authService = widget.authService;
    if (authService == null || _signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.notificationService?.unregisterCurrentDevice();
      await authService.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sign out. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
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
          authService: widget.authService,
        ),
      ),
    );
  }

  List<Widget> _authActions() {
    if (widget.authService == null) return const [];
    if (_currentUser == null) {
      return [
        TextButton(onPressed: _openSignIn, child: const Text('Sign In')),
        TextButton(onPressed: _openSignUp, child: const Text('Register')),
      ];
    }
    return [
      if (_currentUser!.email != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                _currentUser!.email!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      IconButton(
        tooltip: 'Sign out',
        onPressed: _signingOut ? null : _signOut,
        icon: _signingOut
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.logout),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shows'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [..._authActions(), _notificationsAction()],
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
