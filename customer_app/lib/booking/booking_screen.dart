import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../services/auth_service.dart';
import '../routes/app_routes.dart';
import 'booking_controller.dart';
import 'booking_cubit.dart';

/// Seat selection and booking for one slot.
///
/// Provider owns the live slot data and selected seats. BookingCubit owns
/// the asynchronous confirmation action state (loading/success/error).
class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    required this.showId,
    required this.slotId,
    this.showTitle,
    this.slotLabel,
    this.userId,
    this.bookingService,
    this.firestore,
    this.auth,
    this.authService,
  });

  final String showId;
  final String slotId;
  final String? showTitle;
  final String? slotLabel;
  final String? userId;
  final BookingService? bookingService;
  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final AuthService? authService;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  Timer? _expiryRefreshTimer;
  bool _signingIn = false;
  String? _authError;

  @override
  void initState() {
    super.initState();
    _expiryRefreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) { if (mounted) setState(() {}); },
    );
  }

  @override
  void dispose() {
    _expiryRefreshTimer?.cancel();
    super.dispose();
  }

  FirebaseAuth get _auth => widget.auth ?? FirebaseAuth.instance;

  AuthService get _authService =>
      widget.authService ?? AuthService(auth: _auth);

  Future<void> _openAccountScreen({required bool register}) async {
    setState(() {
      _signingIn = true;
      _authError = null;
    });

    try {
      if (_auth.currentUser?.isAnonymous == true) {
        await _auth.signOut();
      }
      if (!mounted) return;
      await Navigator.of(context).pushNamed<bool>(
        register ? CustomerRoutes.signUp : CustomerRoutes.signIn,
        arguments: CustomerAuthRouteArgs(authService: _authService),
      );
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) {
        setState(() => _authError = 'Could not open account screen: $error');
      }
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = widget.userId == null ? _auth.currentUser : null;
    final uid = widget.userId ??
        (currentUser != null && !currentUser.isAnonymous
            ? currentUser.uid
            : null);

    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Book seats')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.account_circle_outlined, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'Please sign in or create a customer account before booking seats.',
                  textAlign: TextAlign.center,
                ),
                if (_authError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _authError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: _signingIn
                      ? null
                      : () => _openAccountScreen(register: false),
                  child: const Text('Sign In'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _signingIn
                      ? null
                      : () => _openAccountScreen(register: true),
                  child: _signingIn
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Create Account'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ChangeNotifierProvider<BookingController>(
      create: (_) => BookingController(
        service: widget.bookingService ?? BookingService(),
        showId: widget.showId,
        slotId: widget.slotId,
        userId: uid,
      ),
      child: Builder(
        builder: (context) => BlocProvider<BookingCubit>(
          create: (_) => BookingCubit(
            controller: context.read<BookingController>(),
          ),
          child: _BookingView(
            userId: uid,
            firestore: widget.firestore ?? (Firebase.apps.isEmpty ? null : FirebaseFirestore.instance),
            showTitle: widget.showTitle,
            slotLabel: widget.slotLabel,
          ),
        ),
      ),
    );
  }
}

class _BookingView extends StatelessWidget {
  const _BookingView({required this.userId, required this.firestore, this.showTitle, this.slotLabel});

  final String userId;
  final FirebaseFirestore? firestore;
  final String? showTitle;
  final String? slotLabel;

  void _showNotice(BuildContext context, BookingController controller) {
    final notice = controller.takeNotice();
    if (notice == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(notice)));
  }

  Future<void> _confirm(BuildContext context) async {
    final cubit = context.read<BookingCubit>();
    await cubit.confirm();
    if (!context.mounted) return;

    final result = cubit.state;
    if (result.status == BookingActionStatus.failure) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(result.message ?? 'Booking failed.')),
        );
      cubit.reset();
      return;
    }

    final booking = result.booking;
    if (booking == null) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
        title: const Text('Booking confirmed'),
        content: Text(
          'Seat${booking.seatCount == 1 ? '' : 's'}: '
          '${booking.seats.join(', ')}',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (context.mounted) cubit.reset();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BookingCubit, BookingActionState>(
      builder: (context, actionState) {
        final controller = context.watch<BookingController>();

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted && !controller.submitting) {
            _showNotice(context, controller);
          }
        });

        final title = [showTitle, slotLabel].whereType<String>().join(' · ');
        final isSubmitting =
            actionState.status == BookingActionStatus.submitting;

        return Scaffold(
          appBar: AppBar(title: Text(title.isEmpty ? 'Book seats' : title)),
          body: switch (controller.status) {
            BookingLoadStatus.loading => const Center(
              child: CircularProgressIndicator(),
            ),
            BookingLoadStatus.error => _ErrorView(
              message: controller.loadError is BookingException
                  ? (controller.loadError! as BookingException).message
                  : 'Could not load the seats.',
              onRetry: controller.retry,
            ),
            BookingLoadStatus.ready => _SeatsView(controller: controller, userId: userId, firestore: firestore),
          },
          bottomNavigationBar: controller.status == BookingLoadStatus.ready
              ? _ConfirmBar(
                  controller: controller,
                  submitting: isSubmitting,
                  onConfirm: () => _confirm(context),
                )
              : null,
        );
      },
    );
  }
}

class _SeatsView extends StatelessWidget {
  const _SeatsView({required this.controller, required this.userId, required this.firestore});

  final BookingController controller;
  final String userId;
  final FirebaseFirestore? firestore;

  @override
  Widget build(BuildContext context) {
    final slot = controller.slot!;
    final theme = Theme.of(context);

    String? banner;
    if (!ShowService.isSlotUpcoming(slot)) {
      banner = 'This time slot has already started. Booking is closed.';
    } else if (slot.status == SlotStatus.cancelled) {
      banner = 'This time slot was cancelled. Booking is closed.';
    } else if (slot.totalBooked >= StadiumLimits.totalSeats) {
      banner = 'This time slot is fully booked.';
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (banner != null)
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                banner,
                style: TextStyle(color: theme.colorScheme.onErrorContainer),
              ),
            ),
          ),
        Text(
          '${slot.availableSeats} of ${slot.totalSeats} seats available',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'STAGE',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelLarge?.copyWith(letterSpacing: 4),
        ),
        const SizedBox(height: 12),
        if (firestore == null)
          SizedBox(
            width: double.infinity,
            child: SeatGrid(
              bookedSeats: slot.bookedSeats,
              selectedSeats: controller.selectedSeats,
              onSeatTap: controller.toggleSeat,
              enabled: controller.isBookable && !controller.submitting,
            ),
          )
        else
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: firestore!.collection('bookings')
                .where('userId', isEqualTo: userId)
                .snapshots(),
            builder: (context, snapshot) {
              final ownSeats = <int>{};
              for (final doc in snapshot.data?.docs ?? const []) {
                final data = doc.data();
                if (data['status'] != BookingStatus.confirmed) continue;
                if (data['showId'] != controller.showId || data['slotId'] != controller.slotId) continue;
                final seats = data['seats'];
                if (seats is List) {
                  ownSeats.addAll(seats.whereType<num>().map((value) => value.toInt()));
                }
              }
              return SizedBox(
                width: double.infinity,
                child: SeatGrid(
                  bookedSeats: slot.bookedSeats,
                  ownBookedSeats: ownSeats,
                  selectedSeats: controller.selectedSeats,
                  onSeatTap: controller.toggleSeat,
                  enabled: controller.isBookable && !controller.submitting,
                ),
              );
            },
          ),
        const SizedBox(height: 16),
        const SeatLegend(),
      ],
    );
  }
}

class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({
    required this.controller,
    required this.submitting,
    required this.onConfirm,
  });

  final BookingController controller;
  final bool submitting;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final count = controller.selectedSeats.length;
    final seats = controller.selectedSeats.toList()..sort();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                count == 0
                    ? 'No seats selected'
                    : '$count selected: ${seats.join(', ')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: controller.canConfirm && !submitting
                  ? onConfirm
                  : null,
              child: submitting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Confirm booking'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
