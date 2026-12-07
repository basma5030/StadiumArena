import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stadium_shared/stadium_shared.dart';

import '../services/show_image_service.dart';

/// Turns any error into a short message for the vendor.
String friendlyError(Object error) {
  if (error is ShowServiceException) return error.message;
  if (error is ImageProcessingException) return error.message;
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'Rejected by Firestore rules. Check the data and try again.';
      case 'unavailable':
        return 'No connection to the server. Check your internet and retry.';
      case 'not-found':
        return 'This item no longer exists.';
      case 'failed-precondition':
        return 'A Firestore index is missing or the data changed. Retry.';
      case 'aborted':
        return 'The data changed while saving. Please try again.';
      default:
        return 'Firestore error (${error.code}). Please try again.';
    }
  }
  if (error is PlatformException) {
    if (error.code.contains('camera_access_denied')) {
      return 'Camera permission was denied.';
    }
    if (error.code.contains('photo_access_denied')) {
      return 'Photo library permission was denied.';
    }
    return 'Could not get the image (${error.code}).';
  }
  return 'Something went wrong. Please try again.';
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String formatDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);

String formatTime(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
    );

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final colors = Theme.of(context).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Back'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: colors.error)
                : null,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
