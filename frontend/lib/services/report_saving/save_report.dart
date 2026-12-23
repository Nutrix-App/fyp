/// Saves a report PDF on this device, without a share sheet: Android's
/// Downloads folder, iOS's Files app (On My iPhone > NutriX), or a browser
/// download on web.
library;

export 'save_report_io.dart' if (dart.library.js_interop) 'save_report_web.dart';
export 'saved_report.dart';
