import 'package:flutter/material.dart';

/// Message shown when an Exercise change couldn't be saved to the account
/// (the change has already been undone by [ExerciseProvider]).
const exerciseSaveFailedMessage = "Couldn't save your progress. Check your internet and try again.";

/// Waits for an [ExerciseProvider] change to save and shows a SnackBar if it
/// failed. Returns whether it saved. The messenger is captured before the
/// wait, so it's safe even if the screen closes meanwhile.
Future<bool> saveOrWarn(BuildContext context, Future<bool> saving) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final saved = await saving;
  if (!saved) {
    messenger?.showSnackBar(const SnackBar(content: Text(exerciseSaveFailedMessage)));
  }
  return saved;
}
