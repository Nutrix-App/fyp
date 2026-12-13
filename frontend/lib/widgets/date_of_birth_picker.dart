import 'package:flutter/material.dart';

import '../utils/birthday.dart';

/// Opens a date-of-birth picker and returns the chosen date (null if
/// cancelled). Screens take one as a parameter so widget tests can pass a
/// fake instead of driving the calendar.
typedef DateOfBirthPicker = Future<DateTime?> Function(BuildContext context, DateTime? current);

/// The real picker: Material calendar opening on the year list (quicker for
/// birth years), limited to ages 1-120.
Future<DateTime?> showDateOfBirthPicker(BuildContext context, DateTime? current) {
  final today = dateOnly(DateTime.now());
  final first = DateTime(today.year - maxAgeYears, today.month, today.day);
  final last = DateTime(today.year - minAgeYears, today.month, today.day);
  var initial = current ?? DateTime(today.year - 25, 1, 1);
  if (initial.isBefore(first)) initial = first;
  if (initial.isAfter(last)) initial = last;
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first,
    lastDate: last,
    initialDatePickerMode: DatePickerMode.year,
    helpText: 'Select your date of birth',
  );
}
