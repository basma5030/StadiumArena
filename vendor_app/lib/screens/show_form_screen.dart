import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../services/show_image_service.dart';
import 'camera_capture_screen.dart';
import '../state/shows_controller.dart';
import '../utils/ui_helpers.dart';
import '../widgets/show_image.dart';

/// Add a new show ([existing] == null) or edit an existing one.
///
/// On success it pops with the show ID.
class ShowFormScreen extends StatefulWidget {
  const ShowFormScreen({super.key, this.existing});

  final ShowModel? existing;

  @override
  State<ShowFormScreen> createState() => _ShowFormScreenState();
}

class _ShowFormScreenState extends State<ShowFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  DateTime? _showDate;
  String _imageBase64 = '';
  bool _processingImage = false;
  bool _saving = false;
  String? _imageError;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final show = widget.existing;
    _title = TextEditingController(text: show?.title ?? '');
    _description = TextEditingController(text: show?.description ?? '');
    _showDate = show?.showDate;
    _imageBase64 = show?.imageBase64 ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _showDate ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      // Allow keeping an existing past date while editing.
      firstDate: initial.isBefore(today) ? initial : today,
      lastDate: DateTime(today.year + 3),
    );
    if (picked != null) setState(() => _showDate = picked);
  }

  Future<void> _pickImage(ImageSource source) async {
    setState(() {
      _processingImage = true;
      _imageError = null;
    });
    try {
      String? encoded;
      if (Platform.isWindows && source == ImageSource.camera) {
        final photo = await Navigator.of(context).push<dynamic>(
          MaterialPageRoute(
            builder: (_) => const CameraCaptureScreen(),
          ),
        );
        if (photo != null) {
          encoded = compressImageToBase64(await photo.readAsBytes());
        }
      } else {
        encoded = await context.read<ShowImageService>().pickImage(source);
      }
      if (!mounted) return;
      final selectedImage = encoded;
      if (selectedImage != null) {
        setState(() => _imageBase64 = selectedImage);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _imageError = friendlyError(error));
    } finally {
      if (mounted) setState(() => _processingImage = false);
    }
  }

  Future<void> _save() async {
    final validForm = _formKey.currentState!.validate();
    setState(() {
      _imageError = _imageBase64.isEmpty ? 'Please choose an image.' : null;
    });
    if (!validForm || _showDate == null || _imageBase64.isEmpty) {
      if (_showDate == null) showMessage(context, 'Please choose the show date.');
      return;
    }

    final controller = context.read<ShowsController>();
    final base = widget.existing;
    final show = ShowModel(
      id: base?.id ?? controller.newShowId(),
      title: _title.text.trim(),
      description: _description.text.trim(),
      imageBase64: _imageBase64,
      showDate: ShowService.dateOnly(_showDate!),
      status: base?.status ?? ShowStatus.active,
      createdAt: base?.createdAt,
      slotCount: base?.slotCount ?? 0,
    );

    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await controller.updateShow(show);
      } else {
        await controller.createShow(show);
      }
      if (!mounted) return;
      showMessage(context, _isEdit ? 'Show updated.' : 'Show created.');
      Navigator.of(context).pop(show.id);
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _processingImage;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit show' : 'Add show')),
      body: AbsorbPointer(
        absorbing: busy,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _ImagePickerField(
                imageBase64: _imageBase64,
                processing: _processingImage,
                error: _imageError,
                onPick: _pickImage,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
                maxLength: StadiumLimits.maxTitleLength,
                textInputAction: TextInputAction.next,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Title is required'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                minLines: 3,
                maxLines: 6,
                maxLength: StadiumLimits.maxDescriptionLength,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Description is required'
                    : null,
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: theme.colorScheme.outline),
                  borderRadius: BorderRadius.circular(4),
                ),
                leading: const Icon(Icons.event),
                title: const Text('Show date'),
                subtitle: Text(
                  _showDate == null
                      ? 'Not selected'
                      : formatDate(context, _showDate!),
                ),
                trailing: const Icon(Icons.edit_calendar),
                onTap: _pickDate,
              ),
              if (_isEdit && (widget.existing!.slotCount > 0)) ...[
                const SizedBox(height: 8),
                Text(
                  'Changing the date moves all slots to the new day at the '
                  'same time. This is not allowed once seats are booked.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.event_seat),
                  title: const Text(
                    '${StadiumLimits.totalSeats} seats per slot (fixed)',
                  ),
                  subtitle: const Text(
                    'Up to ${StadiumLimits.maxSlotsPerShow} slots per show. '
                    'Add slots from the show page after saving.',
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: busy ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save),
                label: Text(_isEdit ? 'Save changes' : 'Create show'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImagePickerField extends StatelessWidget {
  const _ImagePickerField({
    required this.imageBase64,
    required this.processing,
    required this.error,
    required this.onPick,
  });

  final String imageBase64;
  final bool processing;
  final String? error;
  final ValueChanged<ImageSource> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ShowImage(
                imageBase64: imageBase64,
                borderRadius: BorderRadius.circular(12),
              ),
              if (processing)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const CircularProgressIndicator(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: processing ? null : () => onPick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Gallery'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: processing ? null : () => onPick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Camera'),
              ),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          )
        else if (imageBase64.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Compressed image: ${(imageBase64.length / 1024).ceil()} KB '
              '(max 700 KB)',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
