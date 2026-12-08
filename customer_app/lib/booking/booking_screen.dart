import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import 'booking_controller.dart';

/// Seat selection and booking for one slot (Member 5).
///
/// Opened from the show details screen (Member 3):
///
/// ```dart
/// Navigator.of(context).push(MaterialPageRoute(
///   builder: (_) => BookingScreen(
///     showId: show.id,
///     slotId: slot.id,
///     showTitle: show.title,
///     slotLabel: slot.label,
///   ),
/// ));
/// ```
///
/// [userId] defaults to the signed-in Firebase user.
class BookingScreen extends StatelessWidget {
  const BookingScreen({
    super.key,
    required this.showId,
    required this.slotId,
    this.showTitle,
    this.slotLabel,
    this.userId,
    this.bookingService,
  });

  final String showId;
  final String slotId;
  final String? showTitle;
  final String? slotLabel;
  final String? userId;
  final BookingService? bookingService;

  @override
  Widget build(BuildContext context) {
    final uid = userId ?? FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Book seats')),
        body: const Center(child: Text('Please sign in to book seats.')),
      );
    }

    return ChangeNotifierProvider<BookingController>(
      create: (_) => BookingController(
        service: bookingService ?? BookingService(),
        showId: showId,
        slotId: slotId,
        userId: uid,
      ),
      child: _BookingView(showTitle: showTitle, slotLabel: slotLabel),
    );
  }
}

class _BookingView extends StatelessWidget {
  const _BookingView({this.showTitle, this.slotLabel});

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
    final controller = context.read<BookingController>();
    final booking = await controller.confirm();
    if (!context.mounted) return;

    if (booking == null) {
      _showNotice(context, controller);
      return;
    }

    controller.takeNotice();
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
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<BookingController>();

    // Show notices produced by live updates (seat taken by someone else).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted && !controller.submitting) {
        _showNotice(context, controller);
      }
    });

    final title = [
      if (showTitle != null) showTitle!,
      if (slotLabel != null) slotLabel!,
    ].join(' · ');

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
        BookingLoadStatus.ready => _SeatsView(controller: controller),
      },
      bottomNavigationBar: controller.status == BookingLoadStatus.ready
          ? _ConfirmBar(
              controller: controller,
              onConfirm: () => _confirm(context),
            )
          : null,
    );
  }
}

class _SeatsView extends StatelessWidget {
  const _SeatsView({required this.controller});

  final BookingController controller;

  @override
  Widget build(BuildContext context) {
    final slot = controller.slot!;
    final theme = Theme.of(context);

    String? banner;
    if (slot.status == SlotStatus.cancelled) {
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
        FittedBox(
          fit: BoxFit.scaleDown,
          child: SeatGrid(
            bookedSeats: slot.bookedSeats,
            selectedSeats: controller.selectedSeats,
            onSeatTap: controller.toggleSeat,
            enabled: controller.isBookable && !controller.submitting,
          ),
        ),
        const SizedBox(height: 16),
        const SeatLegend(),
      ],
    );
  }
}

class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({required this.controller, required this.onConfirm});

  final BookingController controller;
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
              onPressed: controller.canConfirm ? onConfirm : null,
              child: controller.submitting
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
