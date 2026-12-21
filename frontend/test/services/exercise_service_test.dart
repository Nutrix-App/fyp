import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/saved_exercise_progress.dart';
import 'package:nutrix/services/auth_service.dart' show AuthException;
import 'package:nutrix/services/exercise_service.dart';

void main() {
  const workoutJson = {
    'workoutId': 'w1',
    'planDay': 1,
    'title': 'Day 1 · Cardio',
    'minutes': 14,
    'kcal': 90,
    'exerciseCount': 4,
    'setsDone': 12,
    'seconds': 840,
    'complete': true,
    'completedAt': '2026-12-16T10:00:00.000Z',
  };
  const planJson = {
    'level': 'moderate',
    'startedAt': '2026-12-02T05:00:00.000Z',
    'completedDays': [1],
    'effort': -1,
    'swaps': [
      {'day': 2, 'from': 'crunches', 'to': 'dead_bug'},
    ],
    'partial': {
      'day': 3,
      'sets': [
        {'id': 'crunches', 'done': 2},
      ],
    },
  };
  const progressJson = {
    'monthlyPlan': planJson,
    'workouts': [workoutJson],
  };

  late List<http.Request> sent;
  ExerciseService serviceReturning(int status, Object body) {
    sent = [];
    return ExerciseService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  }

  test('GET progress with the Bearer token, parsed', () async {
    final progress = await serviceReturning(200, progressJson).getProgress(token: 't');

    expect(sent.single.url.path, '/api/exercise/progress');
    expect(sent.single.headers['Authorization'], 'Bearer t');
    expect(progress.monthlyPlan.effort, -1);
    expect(progress.monthlyPlan.swaps, {'2:crunches': 'dead_bug'});
    expect(progress.workouts.single.planDay, 1);
    expect(progress.workouts.single.completedAt, DateTime.utc(2026, 12, 16, 10));
  });

  test('saveMonthlyPlan PUTs the plan in the backend\'s shape', () async {
    final service = serviceReturning(200, progressJson);
    await service.saveMonthlyPlan(token: 't', plan: SavedMonthlyPlan.fromJson(planJson));

    expect(sent.single.method, 'PUT');
    expect(sent.single.url.path, '/api/exercise/monthly-plan');
    expect(jsonDecode(sent.single.body), planJson);
  });

  test('addWorkout POSTs one finished workout', () async {
    final service = serviceReturning(201, progressJson);
    await service.addWorkout(token: 't', workout: SavedWorkout.fromJson(workoutJson));

    expect(sent.single.method, 'POST');
    expect(sent.single.url.path, '/api/exercise/workouts');
    expect(jsonDecode(sent.single.body), workoutJson);
  });

  test('a server error keeps its message and status', () async {
    final service = serviceReturning(500, {'message': 'Server error'});
    expect(
      () => service.getProgress(token: 't'),
      throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 500)),
    );
  });
}
