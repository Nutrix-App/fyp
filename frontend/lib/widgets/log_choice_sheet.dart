import 'package:flutter/material.dart';

import '../models/manual_food.dart';
import '../screens/barcode_scanner_screen.dart';
import '../screens/log_screen.dart';
import '../screens/manual_log_screen.dart';
import '../services/barcode_service.dart';
import '../services/food_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// The central bottom-nav "+" button. Tapping it opens a choice sheet
/// (scan a photo, or log a meal by hand) instead of jumping straight into
/// the camera. [mealType] — set when this was launched from a Home
/// "Today's Meals" card's "+" — is carried into whichever path is picked.
class LogChoiceFab extends StatelessWidget {
  const LogChoiceFab({super.key, this.mealType, this.barcodeService, this.tokenStorage});

  final String? mealType;

  /// Injectable for tests — defaults to a real [BarcodeService] in
  /// production.
  final BarcodeService? barcodeService;

  /// Forwarded to Manual Log (its food search needs the login token).
  final TokenStorage? tokenStorage;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      onPressed: () => showLogChoiceSheet(
        context,
        mealType: mealType,
        barcodeService: barcodeService,
        tokenStorage: tokenStorage,
      ),
      backgroundColor: AppColors.primary,
      shape: const CircleBorder(),
      child: const Icon(Icons.add_rounded, color: Colors.white),
    );
  }
}

enum _LogChoice { scan, manual, barcode }

/// Bottom sheet with "Scan Food (Photo)", "Log Manually", and "Barcode
/// Scan". Same `showModalBottomSheet` shape/heading style as History's
/// filter sheet. Pushes the chosen screen, forwarding [mealType].
Future<void> showLogChoiceSheet(
  BuildContext context, {
  String? mealType,
  BarcodeService? barcodeService,
  TokenStorage? tokenStorage,
}) async {
  final choice = await showModalBottomSheet<_LogChoice>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Add a meal', style: AppTextStyles.headingOf(context)),
            ),
          ),
          _ChoiceTile(
            icon: Icons.photo_camera_rounded,
            title: 'Scan Food (Photo)',
            subtitle: 'Take or pick a photo and let AI identify it',
            onTap: () => Navigator.pop(context, _LogChoice.scan),
          ),
          _ChoiceTile(
            icon: Icons.edit_rounded,
            title: 'Log Manually',
            subtitle: 'Search a dish and enter the amount yourself',
            onTap: () => Navigator.pop(context, _LogChoice.manual),
          ),
          _ChoiceTile(
            icon: Icons.qr_code_scanner_rounded,
            title: 'Barcode Scan',
            subtitle: 'Scan a packaged product to look up its nutrition',
            onTap: () => Navigator.pop(context, _LogChoice.barcode),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  if (choice == null || !context.mounted) return;

  switch (choice) {
    case _LogChoice.scan:
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => LogScreen(mealType: mealType)));
    case _LogChoice.manual:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ManualLogScreen(mealType: mealType, tokenStorage: tokenStorage),
        ),
      );
    case _LogChoice.barcode:
      await _runBarcodeFlow(
        context,
        mealType: mealType,
        barcodeService: barcodeService,
        tokenStorage: tokenStorage,
      );
  }
}

/// Scan -> hand off to [runBarcodeLookupFlow]. Split out so tests can drive
/// the lookup/routing behavior directly with a fake barcode, without needing
/// to exercise the real camera screen (`BarcodeScannerScreen` needs a live
/// platform-channel scanner, unavailable under `flutter test`).
Future<void> _runBarcodeFlow(
  BuildContext context, {
  String? mealType,
  BarcodeService? barcodeService,
  TokenStorage? tokenStorage,
}) async {
  final barcode = await Navigator.of(
    context,
  ).push<String>(MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()));
  if (barcode == null || !context.mounted) return; // scanner closed without a result

  await runBarcodeLookupFlow(
    context,
    barcode: barcode,
    mealType: mealType,
    barcodeService: barcodeService,
    tokenStorage: tokenStorage,
  );
}

/// Look up -> route into Manual Log (pre-filled with the matched product
/// when found, or plain browse otherwise). All navigation here uses
/// `Navigator.of(context)` freshly at each step (never a captured reference
/// held across an `await`), and every step re-checks `context.mounted` first
/// — several `await`s separate this from the original tap, so the calling
/// screen could have been popped in the meantime.
Future<void> runBarcodeLookupFlow(
  BuildContext context, {
  required String barcode,
  String? mealType,
  BarcodeService? barcodeService,
  // Forwarded to Manual Log — injectable for tests.
  FoodService? foodService,
  TokenStorage? tokenStorage,
}) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  ManualFood? food;
  String? errorMessage;
  try {
    food = await (barcodeService ?? BarcodeService()).lookup(barcode);
  } on BarcodeLookupException catch (e) {
    errorMessage = e.message;
  }

  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop(); // close the loading dialog

  if (errorMessage != null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessage)));
    return;
  }

  if (food == null) {
    // Covers both "genuinely not found" and "doesn't look like a food
    // product" — BarcodeService already collapses both to `null`.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Product not found. Please enter details manually.')),
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ManualLogScreen(
          mealType: mealType,
          foodService: foodService,
          tokenStorage: tokenStorage,
        ),
      ),
    );
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ManualLogScreen(
        mealType: mealType,
        initialFood: food,
        foodService: foodService,
        tokenStorage: tokenStorage,
      ),
    ),
  );
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: AppColors.accentOf(context).withValues(alpha: 0.12),
        child: Icon(icon, color: AppColors.accentOf(context)),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimaryOf(context),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
      ),
    );
  }
}
