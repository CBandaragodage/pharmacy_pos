enum ExpiryStatus { valid, nearExpiry, expired, unknown }

DateTime _normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

ExpiryStatus getExpiryStatus(DateTime? expiryDate, {int nearExpiryDays = 30}) {
  if (expiryDate == null) {
    return ExpiryStatus.unknown;
  }

  final today = _normalizeDate(DateTime.now());
  final expiry = _normalizeDate(expiryDate);
  final difference = expiry.difference(today).inDays;

  if (difference < 0) {
    return ExpiryStatus.expired;
  }

  final threshold = nearExpiryDays < 0 ? 0 : nearExpiryDays;
  if (difference <= threshold) {
    return ExpiryStatus.nearExpiry;
  }

  return ExpiryStatus.valid;
}

/// Returns the number of calendar days until expiry.
///
/// Negative values indicate an overdue expiry. Returns null when the date is
/// unknown.
int? daysUntilExpiry(DateTime? expiryDate) {
  if (expiryDate == null) {
    return null;
  }

  final today = _normalizeDate(DateTime.now());
  final expiry = _normalizeDate(expiryDate);
  return expiry.difference(today).inDays;
}

/// Returns the number of calendar days by which the date is overdue.
///
/// Returns 0 for dates that expire today or later, and null when the date is
/// unknown.
int? daysOverdue(DateTime? expiryDate) {
  final days = daysUntilExpiry(expiryDate);
  if (days == null) {
    return null;
  }
  return days < 0 ? -days : 0;
}

String expiryStatusLabel(ExpiryStatus status) {
  return switch (status) {
    ExpiryStatus.valid => 'Valid',
    ExpiryStatus.nearExpiry => 'Expiring soon',
    ExpiryStatus.expired => 'Expired',
    ExpiryStatus.unknown => 'Unknown expiry',
  };
}
