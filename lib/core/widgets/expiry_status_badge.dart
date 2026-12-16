import 'package:flutter/material.dart';

import '../utils/expiry_helper.dart';
import 'status_badge.dart';

/// Compact badge showing a medicine's expiry status.
class ExpiryStatusBadge extends StatelessWidget {
  const ExpiryStatusBadge({
    super.key,
    required this.expiryDate,
    this.nearExpiryDays = 30,
    this.showDays = false,
  });

  final DateTime? expiryDate;
  final int nearExpiryDays;
  final bool showDays;

  @override
  Widget build(BuildContext context) {
    final status = getExpiryStatus(expiryDate, nearExpiryDays: nearExpiryDays);

    if (status == ExpiryStatus.unknown) {
      return const SizedBox.shrink();
    }

    final (tone, icon) = switch (status) {
      ExpiryStatus.expired => (BadgeTone.danger, Icons.warning_amber_rounded),
      ExpiryStatus.nearExpiry => (BadgeTone.warning, Icons.schedule_rounded),
      ExpiryStatus.valid => (
        BadgeTone.success,
        Icons.check_circle_outline_rounded,
      ),
      ExpiryStatus.unknown => (BadgeTone.neutral, Icons.help_outline_rounded),
    };

    return StatusBadge(label: _label(status), tone: tone, icon: icon);
  }

  String _label(ExpiryStatus status) {
    final baseLabel = expiryStatusLabel(status);
    if (!showDays) {
      return baseLabel;
    }

    final days = daysUntilExpiry(expiryDate);
    if (days == null) {
      return baseLabel;
    }

    if (status == ExpiryStatus.expired) {
      final overdue = daysOverdue(expiryDate) ?? 0;
      return overdue == 1
          ? '$baseLabel (1 day overdue)'
          : '$baseLabel ($overdue days overdue)';
    }

    if (status == ExpiryStatus.nearExpiry) {
      if (days == 0) {
        return '$baseLabel (today)';
      }
      if (days == 1) {
        return '$baseLabel (1 day)';
      }
      return '$baseLabel ($days days)';
    }

    if (days == 1) {
      return '$baseLabel (1 day)';
    }
    return '$baseLabel ($days days)';
  }
}
