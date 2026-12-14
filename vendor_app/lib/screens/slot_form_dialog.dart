import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../utils/ui_helpers.dart';

class SlotFormResult {
  const SlotFormResult(this.label, this.startAt);
  final String label;
  final DateTime startAt;
}

/// Moves a slot to [showDate] while preserving its selected time of day.
SlotFormResult moveSlotFormResultToDate(
  SlotFormResult slot,
  DateTime showDate,
) {
  return SlotFormResult(
    slot.label,
    DateTime(
      showDate.year,
      showDate.month,
      showDate.day,
      slot.startAt.hour,
      slot.startAt.minute,
    ),
  );
}

/// Asks for a slot label and a start time. The day is always the show day,
/// so `startAt` can never fall outside `showDate`.
///
/// When editing a slot that has booked seats, only the label can change.
Future<SlotFormResult?> showSlotFormDialog(
  BuildContext context, {
  required DateTime showDate,
  SlotModel? existing,
}) {
  return showDialog<SlotFormResult>(
    context: context,
    builder: (_) => _SlotFormDialog(showDate: showDate, existing: existing),
  );
}

class _SlotFormDialog extends StatefulWidget {
  const _SlotFormDialog({required this.showDate, this.existing});

  final DateTime showDate;
  final SlotModel? existing;

  @override
  State<_SlotFormDialog> createState() => _SlotFormDialogState();
}

class _SlotFormDialogState extends State<_SlotFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _label;
  TimeOfDay? _time;

  bool get _timeLocked => widget.existing?.hasBookings ?? false;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.existing?.label ?? '');
    final start = widget.existing?.startAt;
    _time = start == null ? null : TimeOfDay.fromDateTime(start);
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 18, minute: 0),
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_time == null) {
      showMessage(context, 'Please choose the start time.');
      return;
    }
    final day = widget.showDate;
    Navigator.of(context).pop(
      SlotFormResult(
        _label.text.trim(),
        DateTime(day.year, day.month, day.day, _time!.hour, _time!.minute),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit slot' : 'Add slot'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _label,
              autofocus: !isEdit,
              maxLength: StadiumLimits.maxSlotLabelLength,
              decoration: const InputDecoration(
                labelText: 'Label (e.g. Evening)',
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Label is required'
                  : null,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: !_timeLocked,
              leading: const Icon(Icons.schedule),
              title: Text(
                _time == null ? 'Choose start time' : _time!.format(context),
              ),
              subtitle: Text(
                _timeLocked
                    ? 'Seats are booked: the time cannot change.'
                    : 'On ${formatDate(context, widget.showDate)}',
              ),
              onTap: _timeLocked ? null : _pickTime,
            ),
            const SizedBox(height: 4),
            Text(
              '${StadiumLimits.totalSeats} seats (fixed)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEdit ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}
