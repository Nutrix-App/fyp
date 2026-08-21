import 'package:flutter/material.dart';
import '../models/log_entry.dart';
import '../theme/app_colors.dart';

class LogEntryCard extends StatelessWidget {
  const LogEntryCard({super.key, required this.entry});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final _LogStyle style = switch (entry.status) {
      LogStatus.withinRange => _LogStyle(
        accent: AppColors.primary,
        icon: Icons.calendar_today_rounded,
        statusColor: AppColors.textSecondary,
        statusWeight: FontWeight.w400,
        muted: false,
      ),
      LogStatus.limitExceeded => _LogStyle(
        accent: AppColors.error,
        icon: Icons.warning_rounded,
        statusColor: AppColors.error,
        statusWeight: FontWeight.w700,
        muted: false,
      ),
      LogStatus.streak => _LogStyle(
        accent: AppColors.primary.withValues(alpha: 0.4),
        icon: Icons.calendar_today_rounded,
        statusColor: AppColors.textMuted,
        statusWeight: FontWeight.w400,
        muted: true,
      ),
    };

    final kcalColor = entry.status == LogStatus.limitExceeded
        ? AppColors.error
        : (style.muted ? AppColors.textMuted : AppColors.primary);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: style.accent,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: style.accent.withValues(alpha: 0.12),
                      child: Icon(style.icon, color: style.accent, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.dishName,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: style.muted ? AppColors.textMuted : AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            entry.dateLabel,
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                          Text(
                            entry.statusText,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: style.statusWeight,
                              color: style.statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${entry.kcal}',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: kcalColor,
                          ),
                        ),
                        const Text(
                          'kcal',
                          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogStyle {
  const _LogStyle({
    required this.accent,
    required this.icon,
    required this.statusColor,
    required this.statusWeight,
    required this.muted,
  });

  final Color accent;
  final IconData icon;
  final Color statusColor;
  final FontWeight statusWeight;
  final bool muted;
}
