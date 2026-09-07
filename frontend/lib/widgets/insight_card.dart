import 'package:flutter/material.dart';

import '../models/insight.dart';
import '../theme/app_colors.dart';

/// A single nutrition-insight card — an icon + tinted panel keyed to the
/// [InsightType]. Used both on the Insights tab and the Home dashboard's
/// insights section.
class InsightCard extends StatelessWidget {
  const InsightCard({super.key, required this.insight, this.compact = false});

  final Insight insight;

  /// Tighter padding / smaller text for the Home-dashboard section.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(insight.type, context);
    final pad = compact ? 12.0 : 16.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: style.color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(style.icon, color: style.color, size: compact ? 18 : 20),
          SizedBox(width: compact ? 10 : 12),
          Expanded(
            child: Text(
              insight.message,
              style: TextStyle(
                fontSize: compact ? 12.5 : 13.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  _InsightStyle _styleFor(InsightType type, BuildContext context) {
    switch (type) {
      case InsightType.warning:
        return const _InsightStyle(Icons.error_outline_rounded, AppColors.error);
      case InsightType.positive:
        return _InsightStyle(Icons.check_circle_outline_rounded, AppColors.accentOf(context));
      case InsightType.prompt:
        return _InsightStyle(Icons.notes_rounded, AppColors.info);
      case InsightType.suggestion:
        return _InsightStyle(Icons.lightbulb_outline_rounded, AppColors.accentOf(context));
    }
  }
}

class _InsightStyle {
  const _InsightStyle(this.icon, this.color);
  final IconData icon;
  final Color color;
}
