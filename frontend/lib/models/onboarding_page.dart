import 'package:flutter/widgets.dart';

class OnboardingPage {
  const OnboardingPage({
    required this.title,
    required this.subtitle,
    required this.illustrationBuilder,
  });

  final String title;
  final String subtitle;
  final WidgetBuilder illustrationBuilder;
}
