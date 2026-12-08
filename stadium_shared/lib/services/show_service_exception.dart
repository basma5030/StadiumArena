/// Reasons a [ShowService] operation can be rejected.
enum ShowServiceError {
  notFound,
  alreadyExists,
  invalidData,
  showNotActive,
  slotLimitReached,
  slotOutsideShowDate,
  slotHasBookings,
  slotCancelled,
  imageRequired,
  imageTooLarge,
  documentTooLarge,
  tooManyWrites,
}

/// A business-rule violation raised by [ShowService].
///
/// [message] is written for the end user and can be shown directly in a
/// SnackBar or dialog.
class ShowServiceException implements Exception {
  final ShowServiceError code;
  final String message;

  const ShowServiceException(this.code, this.message);

  @override
  String toString() => 'ShowServiceException(${code.name}): $message';
}

/// Result of [ShowService.deleteShow].
enum ShowDeletionResult {
  /// The show had no booked seats: the show and all its slots were removed.
  deleted,

  /// The show had booked seats: it was marked `cancelled` (soft delete), its
  /// slots were cancelled and every booking document was kept.
  cancelled,
}
