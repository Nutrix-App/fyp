// Helpers that stop the barcode scanner from taking the first thing it sees.

/// True when [code] is a well-formed product barcode (EAN-13, EAN-8,
/// UPC-A): digits only, the right length, and the last digit matches the
/// GS1 check digit. A misread almost always fails this check.
bool isValidProductBarcode(String code) {
  if (!RegExp(r'^\d+$').hasMatch(code)) return false;
  if (code.length != 8 && code.length != 12 && code.length != 13) return false;
  final digits = code.split('').map(int.parse).toList();
  final check = digits.removeLast();
  var sum = 0;
  // From the right, the digits next to the check digit are weighted 3, then 1.
  for (var i = 0; i < digits.length; i++) {
    final fromRight = digits.length - 1 - i;
    sum += digits[i] * (fromRight.isEven ? 3 : 1);
  }
  return (10 - sum % 10) % 10 == check;
}

/// Accepts a barcode only after the camera has read the same value
/// [needed] times in a row, each read no more than [maxGap] after the last.
/// A different value, or a pause, starts the count again.
class BarcodeConfirmer {
  BarcodeConfirmer({this.needed = 3, this.maxGap = const Duration(milliseconds: 1200)});

  final int needed;
  final Duration maxGap;

  String? _candidate;
  int _count = 0;
  DateTime? _lastAt;

  /// The value being checked right now (shown as "Hold steady").
  String? get candidate => _candidate;

  /// How far the check has got, 0..1.
  double get progress => _candidate == null ? 0 : _count / needed;

  /// Adds one read. Returns the barcode once it has been read [needed]
  /// times in a row, otherwise null.
  String? add(String code, DateTime at) {
    final last = _lastAt;
    final stale = last != null && at.difference(last) > maxGap;
    if (code != _candidate || stale) {
      _candidate = code;
      _count = 0;
    }
    _count++;
    _lastAt = at;
    if (_count >= needed) {
      reset();
      return code;
    }
    return null;
  }

  void reset() {
    _candidate = null;
    _count = 0;
    _lastAt = null;
  }
}
