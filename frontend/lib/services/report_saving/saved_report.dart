/// Where a downloaded report went, said in words the user knows (a folder
/// name, not a path).
class SavedReport {
  const SavedReport({required this.place, required this.fileName});

  /// e.g. "Downloads", "Files › On My iPhone › NutriX".
  final String place;
  final String fileName;
}
