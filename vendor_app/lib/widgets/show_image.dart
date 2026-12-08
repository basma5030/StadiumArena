import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Displays a Base64 show image. Decoding happens once per value, not on
/// every rebuild.
class ShowImage extends StatefulWidget {
  const ShowImage({
    super.key,
    required this.imageBase64,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.cacheHeight,
    this.borderRadius = BorderRadius.zero,
  });

  final String imageBase64;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? cacheWidth;
  final int? cacheHeight;
  final BorderRadius borderRadius;

  @override
  State<ShowImage> createState() => _ShowImageState();
}

class _ShowImageState extends State<ShowImage> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(covariant ShowImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageBase64 != widget.imageBase64) _decode();
  }

  void _decode() {
    if (widget.imageBase64.isEmpty) {
      _bytes = null;
      return;
    }
    try {
      _bytes = base64Decode(widget.imageBase64);
    } on FormatException {
      _bytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final child = bytes == null
        ? _placeholder(context)
        : Image.memory(
            bytes,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            cacheWidth: widget.cacheWidth ??
                (widget.width == null ? null : (widget.width! * 2).round()),
            cacheHeight: widget.cacheHeight ??
                (widget.height == null ? null : (widget.height! * 2).round()),
            gaplessPlayback: true,
            errorBuilder: (context, _, _) => _placeholder(context),
          );
    return ClipRRect(borderRadius: widget.borderRadius, child: child);
  }

  Widget _placeholder(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: widget.width,
      height: widget.height,
      color: colors.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: colors.onSurfaceVariant),
    );
  }
}
