import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'confirm_log_screen.dart';

/// Placeholder — the real camera capture UI comes later
/// (design/Live AI Camera Viewfinder.png, needs a camera-plugin
/// integration). Per CLAUDE.md, the real flow is Capture -> Analyzing ->
/// Result, not a live-detection overlay. The "preview" button below is a
/// temporary bridge so the finished Confirm & Log screen is reachable
/// until the capture step exists.
class LogScreen extends StatelessWidget {
  const LogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Camera capture — coming next'),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ConfirmLogScreen()),
                ),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.primary),
                child: const Text('Preview: Confirm & Log screen (dummy data)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
