import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/insights_screen.dart';
import 'package:nutrix/services/insights_service.dart';

import 'support/fake_insights_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  InsightsProvider providerWith(InsightsService service) => InsightsProvider(
        service: service,
        tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
      );

  Widget wrap(InsightsProvider insightsProvider) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider<InsightsProvider>.value(value: insightsProvider),
        ],
        child: const MaterialApp(home: InsightsScreen()),
      );

  Future<void> pumpTall(WidgetTester tester, InsightsProvider provider) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(provider));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the header, subtitle, and fetched insight cards', (tester) async {
    await pumpTall(tester, providerWith(fakeInsightsService()));

    expect(find.text('Insights'), findsOneWidget); // top-bar title
    expect(find.text("Based on the meals you've logged"), findsOneWidget);
    expect(find.textContaining('low on protein today'), findsOneWidget);
  });

  testWidgets('renders a warning card (with its icon) for a calories-over insight', (
    tester,
  ) async {
    await pumpTall(
      tester,
      providerWith(
        fakeInsightsService(insights: const [
          {
            'id': 'calories-over',
            'type': 'warning',
            'nutrient': 'calories',
            'message': "You're 300 kcal over today's goal (2300 / 2000 kcal).",
          },
        ]),
      ),
    );

    expect(find.textContaining('300 kcal over'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  });

  testWidgets('an incomplete-setup response renders the prompt card', (tester) async {
    await pumpTall(
      tester,
      providerWith(
        fakeInsightsService(
          goals: null,
          insights: const [
            {
              'id': 'setup-incomplete',
              'type': 'prompt',
              'nutrient': null,
              'message':
                  'Finish your profile setup so NutriX can tailor these insights to you.',
            },
          ],
        ),
      ),
    );

    expect(find.textContaining('Finish your profile setup'), findsOneWidget);
  });

  testWidgets('a failed fetch shows an error message and a Retry button', (tester) async {
    await pumpTall(tester, providerWith(failingInsightsService(message: 'Boom')));

    expect(find.text('Boom'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a loading fetch shows a spinner first', (tester) async {
    final provider = providerWith(
      fakeInsightsService(delay: const Duration(milliseconds: 200)),
    );
    await tester.pumpWidget(wrap(provider));
    await tester.pump(); // let the post-frame load() kick off

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.textContaining('low on protein today'), findsOneWidget);
  });

  testWidgets('the top-bar Back arrow pops the screen (straight back to where it was pushed from)', (
    tester,
  ) async {
    final provider = providerWith(fakeInsightsService());
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider<InsightsProvider>.value(value: provider),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const InsightsScreen()),
                  ),
                  child: const Text('Open Insights'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Insights'));
    await tester.pumpAndSettle();
    expect(find.text("Based on the meals you've logged"), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open Insights'), findsOneWidget); // back on the launcher
    expect(find.text("Based on the meals you've logged"), findsNothing);
  });
}
