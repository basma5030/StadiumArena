import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../state/shows_controller.dart';
import '../state/slots_controller.dart';
import '../utils/ui_helpers.dart';
import '../widgets/show_image.dart';
import '../widgets/state_views.dart';
import 'show_form_screen.dart';
import 'slot_form_dialog.dart';
import 'slot_seats_screen.dart';

/// Show information + slot management (add / edit / delete / cancel).
class ShowDetailsScreen extends StatelessWidget {
  const ShowDetailsScreen({super.key, required this.showId});

  final String showId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<SlotsController>(
      create: (context) => SlotsController(context.read<ShowService>(), showId),
      child: _ShowDetailsView(showId: showId),
    );
  }
}

class _ShowDetailsView extends StatefulWidget {
  const _ShowDetailsView({required this.showId});

  final String showId;

  @override
  State<_ShowDetailsView> createState() => _ShowDetailsViewState();
}

class _ShowDetailsViewState extends State<_ShowDetailsView> {
  bool _busy = false;

  /// Runs a write operation with a loading overlay and user feedback.
  Future<bool> _run(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showMessage(context, success);
      return true;
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editShow(ShowModel show) async {
    await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => ShowFormScreen(existing: show)),
    );
  }

  Future<void> _deleteShow(ShowModel show) async {
    final slots = context.read<SlotsController>().slots;
    final hasBookings = slots.any((slot) => slot.hasBookings);

    final ok = await confirm(
      context,
      title: 'Delete "${show.title}"?',
      message: hasBookings
          ? 'Seats are already booked for this show. It will be CANCELLED: '
                'hidden from customers and closed for booking. Existing '
                'bookings are kept.'
          : 'The show and its ${slots.length} slot(s) will be deleted '
                'permanently.',
      confirmLabel: hasBookings ? 'Cancel show' : 'Delete',
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      final result = await context.read<ShowsController>().deleteShow(show.id);
      if (!mounted) return;
      showMessage(
        context,
        result == ShowDeletionResult.deleted
            ? 'Show deleted.'
            : 'Show cancelled. Bookings were kept.',
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addSlot(ShowModel show) async {
    final slots = context.read<SlotsController>();
    final result = await showSlotFormDialog(context, showDate: show.showDate);
    if (result == null || !mounted) return;
    await _run(
      () => slots.addSlot(label: result.label, startAt: result.startAt),
      'Slot added.',
    );
  }

  Future<void> _editSlot(ShowModel show, SlotModel slot) async {
    final slots = context.read<SlotsController>();
    final result = await showSlotFormDialog(
      context,
      showDate: show.showDate,
      existing: slot,
    );
    if (result == null || !mounted) return;
    await _run(
      () => slots.updateSlot(
        slot,
        label: result.label,
        // A booked slot keeps its original time.
        startAt: slot.hasBookings ? slot.startAt : result.startAt,
      ),
      'Slot updated.',
    );
  }

  Future<void> _deleteSlot(SlotModel slot) async {
    final slots = context.read<SlotsController>();
    final ok = await confirm(
      context,
      title: 'Delete slot "${slot.label}"?',
      message: 'This slot has no bookings and will be deleted permanently.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    await _run(() => slots.deleteSlot(slot.id), 'Slot deleted.');
  }

  Future<void> _cancelSlot(SlotModel slot) async {
    final slots = context.read<SlotsController>();
    final ok = await confirm(
      context,
      title: 'Cancel slot "${slot.label}"?',
      message:
          'This slot has ${slot.totalBooked} booked seat(s), so it cannot be '
          'deleted. Cancelling stops new bookings and keeps existing ones.',
      confirmLabel: 'Cancel slot',
    );
    if (!ok || !mounted) return;
    await _run(() => slots.cancelSlot(slot.id), 'Slot cancelled.');
  }

  void _openSlotSeats(ShowModel show, SlotModel slot) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SlotSeatsScreen(
          showId: show.id,
          showTitle: show.title,
          slotId: slot.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shows = context.watch<ShowsController>();
    final show = shows.showById(widget.showId);

    if (show == null) {
      return Scaffold(
        appBar: AppBar(),
        body: shows.status == LoadStatus.loading
            ? const LoadingView()
            : const EmptyView(
                icon: Icons.event_busy,
                message: 'This show is no longer available.',
              ),
      );
    }

    final slotsController = context.watch<SlotsController>();

    return Scaffold(
      appBar: AppBar(
        title: Text(show.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Edit show',
            icon: const Icon(Icons.edit),
            onPressed: _busy ? null : () => _editShow(show),
          ),
          IconButton(
            tooltip: 'Delete show',
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy || slotsController.status != LoadStatus.ready
                ? null
                : () => _deleteShow(show),
          ),
        ],
      ),
      floatingActionButton:
          slotsController.status == LoadStatus.ready &&
              slotsController.canAddSlot
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : () => _addSlot(show),
              icon: const Icon(Icons.add),
              label: const Text('Add slot'),
            )
          : null,
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ShowImage(
                  imageBase64: show.imageBase64,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(height: 12),
              Text(show.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.event, size: 18),
                  const SizedBox(width: 6),
                  Text(formatDate(context, show.showDate)),
                ],
              ),
              const SizedBox(height: 8),
              Text(show.description),
              const Divider(height: 32),
              _SlotsSection(
                controller: slotsController,
                busy: _busy,
                onOpen: (slot) => _openSlotSeats(show, slot),
                onEdit: (slot) => _editSlot(show, slot),
                onDelete: _deleteSlot,
                onCancel: _cancelSlot,
              ),
            ],
          ),
          if (_busy)
            const Positioned.fill(
              child: ColoredBox(
                color: Colors.black26,
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}

class _SlotsSection extends StatelessWidget {
  const _SlotsSection({
    required this.controller,
    required this.busy,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
    required this.onCancel,
  });

  final SlotsController controller;
  final bool busy;
  final ValueChanged<SlotModel> onOpen;
  final ValueChanged<SlotModel> onEdit;
  final ValueChanged<SlotModel> onDelete;
  final ValueChanged<SlotModel> onCancel;

  @override
  Widget build(BuildContext context) {
    final header = Text(
      'Slots (${controller.slots.length}/${StadiumLimits.maxSlotsPerShow})',
      style: Theme.of(context).textTheme.titleMedium,
    );

    switch (controller.status) {
      case LoadStatus.loading:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [header, const SizedBox(height: 24), const LoadingView()],
        );
      case LoadStatus.error:
        return ErrorView(
          message: 'Could not load slots.\n${friendlyError(controller.error!)}',
          onRetry: controller.retry,
        );
      case LoadStatus.ready:
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (!controller.canAddSlot)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Maximum of ${StadiumLimits.maxSlotsPerShow} slots reached.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 8),
        if (controller.slots.isEmpty)
          const EmptyView(
            icon: Icons.schedule,
            message: 'No slots yet.\nTap "Add slot" to add one.',
          )
        else
          for (final slot in controller.slots)
            _SlotTile(
              slot: slot,
              enabled: !busy,
              onOpen: () => onOpen(slot),
              onEdit: () => onEdit(slot),
              onDelete: () => onDelete(slot),
              onCancel: () => onCancel(slot),
            ),
      ],
    );
  }
}

enum _SlotAction { edit, delete, cancel }

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.slot,
    required this.enabled,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
    required this.onCancel,
  });

  final SlotModel slot;
  final bool enabled;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final seats = [...slot.bookedSeats]..sort();

    final (statusText, statusColor) = switch (slot.status) {
      SlotStatus.cancelled => ('Cancelled', colors.error),
      SlotStatus.full => ('Full', colors.tertiary),
      _ => ('Available', colors.primary),
    };

    return Card(
      child: ListTile(
        enabled: enabled,
        onTap: enabled ? onOpen : null,
        leading: const Icon(Icons.schedule),
        title: Text('${formatTime(context, slot.startAt)}  ·  ${slot.label}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Booked ${slot.totalBooked}/${slot.totalSeats}  ·  $statusText',
              style: TextStyle(color: statusColor),
            ),
            if (seats.isNotEmpty) Text('Seats: ${seats.join(', ')}'),
          ],
        ),
        isThreeLine: seats.isNotEmpty,
        trailing: slot.isCancelled
            ? null
            : PopupMenuButton<_SlotAction>(
                enabled: enabled,
                onSelected: (action) {
                  switch (action) {
                    case _SlotAction.edit:
                      onEdit();
                    case _SlotAction.delete:
                      onDelete();
                    case _SlotAction.cancel:
                      onCancel();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: _SlotAction.edit,
                    child: Text('Edit'),
                  ),
                  if (slot.hasBookings)
                    const PopupMenuItem(
                      value: _SlotAction.cancel,
                      child: Text('Cancel slot'),
                    )
                  else
                    const PopupMenuItem(
                      value: _SlotAction.delete,
                      child: Text('Delete'),
                    ),
                ],
              ),
      ),
    );
  }
}
