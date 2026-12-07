import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:stadium_shared/stadium_shared.dart';

export 'package:image_picker/image_picker.dart' show ImageSource;

class ImageProcessingException implements Exception {
  const ImageProcessingException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Picks a show image from the Gallery or Camera and turns it into a
/// compressed JPEG encoded as Base64 that is at most 700 KB.
///
/// Firebase Storage is not used (no Blaze plan); the Base64 string is stored
/// in the show document as `imageBase64`.
class ShowImageService {
  const ShowImageService();

  /// Returns `null` when the user cancels the picker.
  Future<String?> pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: source,
      // First, cheap native resize/compression done by the picker.
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 75,
    );
    if (file == null) return null;

    final bytes = await file.readAsBytes();
    return compute(compressImageToBase64, bytes);
  }
}

/// Top-level so it can run in a background isolate with [compute].
///
/// Keeps a JPEG as-is when it already fits; otherwise decodes, fixes EXIF
/// orientation, then lowers quality and dimensions until the Base64 string
/// fits in [StadiumLimits.maxImageBase64Bytes].
String compressImageToBase64(Uint8List bytes) {
  const limit = StadiumLimits.maxImageBase64Bytes;

  final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
  if (isJpeg) {
    final direct = base64Encode(bytes);
    if (direct.length <= limit) return direct;
  }

  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const ImageProcessingException(
      'This image format is not supported. Please choose a JPG or PNG image.',
    );
  }
  final image = img.bakeOrientation(decoded);

  var maxSide = 1024;
  var quality = 80;

  while (true) {
    final needsResize = image.width > maxSide || image.height > maxSide;
    final resized = needsResize
        ? img.copyResize(
            image,
            width: image.width >= image.height ? maxSide : null,
            height: image.height > image.width ? maxSide : null,
            interpolation: img.Interpolation.average,
          )
        : image;

    final encoded = base64Encode(img.encodeJpg(resized, quality: quality));
    if (encoded.length <= limit) return encoded;

    if (quality > 45) {
      quality -= 15;
    } else if (maxSide > 320) {
      maxSide = (maxSide * 0.75).round();
      quality = 70;
    } else {
      throw const ImageProcessingException(
        'The image is still larger than 700 KB after compression. '
        'Please choose another image.',
      );
    }
  }
}
