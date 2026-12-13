import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/saved_exercise_progress.dart';
import 'package:nutrix/services/auth_service.dart' show AuthException;
import 'package:nutrix/services/exercise_service.dart';

void main() {
  const progressJson = {
    'challenges': [
      {'challengeId': 'core_crusher', 'startedAt': '2026-12-01T05:00:00.000Z', 'completedDays': [1, 2]},
    ],
    'customPlans': [
      {
        'planId': 'p1',
        'title': '20 min Beginner · Abs',
        'bodyParts': ['abs'],
        'level': 'beginner',
        'durationMinutes': 20,
        'exerciseIds': ['crunches', 'plank'],
        'createdAt': '2026-12-13T10:00:00.000Z',
      },
    ],
    'monthlyPlan': {'level': 'moderate', 'startedAt': '2026-12-02T05:00:00.000Z', 'completedDays': [1]},
  };

  late List<http.Request> sent;
  ExerciseService serviceReturning(int status, Object body) {
    sent = [];
    return ExerciseService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response(jsonEncode(body), status);
      }),
    );
  }

  test('GET /api/exercise/progress with the Bearer token, parsed', () async {
    final service = serviceReturning(200, progressJson);
    final progress = await service.getProgress(token: 't');

    expect(sent.single.method, 'GET');
    expect(sent.single.url.toString(), 'http://localhost:5000/api/exercise/progress');
    expect(sent.single.headers['Authorization'], 'Bearer t');
    expect(progress.challenges.single.challengeId, 'core_crusher');
    expect(progress.challenges.single.completedDays, {1, 2});
    expect(progress.customPlans.single.exerciseIds, ['crunches', 'plank']);
    expect(progress.monthlyPlan.level, 'moderate');
    expect(progress.monthlyPlan.startedAt, DateTime.utc(2026, 12, 2, 5));
  });

  test('each write uses its own method and path', () async {
    final service = serviceReturning(200, progressJson);
    await service.startChallenge(token: 't', challengeId: 'core_crusher');
    await service.completeChallengeDay(token: 't', challengeId: 'core_crusher', day: 3);
    await service.deleteCustomPlan(token: 't', planId: 'p1');

    expect(sent.map((r) => '${r.method} ${r.url.path}').toList(), [
      'POST /api/exercise/challenges/core_crusher/start',
      'POST /api/exercise/challenges/core_crusher/days/3',
      'DELETE /api/exercise/custom-plans/p1',
    ]);
  });

  test('saving a custom plan and the monthly plan sends JSON bodies', () async {
    final service = serviceReturning(201, progressJson);
    await service.saveCustomPlan(
      token: 't',
      plan: SavedCustomPlan(
        planId: 'p1',
        title: 'T',
        bodyParts: const ['abs'],
        level: 'beginner',
        durationMinutes: 20,
        exerciseIds: const ['plank'],
        createdAt: DateTime.utc(2026, 12, 13, 10),
      ),
    );
    await service.saveMonthlyPlan(
      token: 't',
      plan: SavedMonthlyPlan(level: null, startedAt: DateTime.utc(2026, 12, 2), completedDays: const {3, 1}),
    );

    expect(sent[0].method, 'POST');
    expect(sent[0].headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(sent[0].body), {
      'planId': 'p1',
      'title': 'T',
      'bodyParts': ['abs'],
      'level': 'beginner',
      'durationMinutes': 20,
      'exerciseIds': ['plank'],
      'createdAt': '2026-12-13T10:00:00.000Z',
    });
    expect(sent[1].method, 'PUT');
    expect(sent[1].url.path, '/api/exercise/monthly-plan');
    expect(jsonDecode(sent[1].body), {
      'level': null,
      'startedAt': '2026-12-02T00:00:00.000Z',
      'completedDays': [1, 3],
    });
  });

  test('a backend error becomes an AuthException with its message and status', () async {
    final service = serviceReturning(404, {'message': 'Plan not found'});
    await expectLater(
      service.deleteCustomPlan(token: 't', planId: 'x'),
      throwsA(isA<AuthException>()
          .having((e) => e.message, 'message', 'Plan not found')
          .having((e) => e.statusCode, 'statusCode', 404)),
    );
  });

  test('no connection gives a readable message', () async {
    final service = ExerciseService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    await expectLater(
      service.getProgress(token: 't'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Could not connect'))),
    );
  });
}
