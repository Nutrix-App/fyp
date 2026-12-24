import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/models/analysis_result.dart';
import 'package:nutrix/models/manual_food.dart';

ManualFood photoFood(String key) {
  final ref = dishReferenceData[key]!;
  return ManualFood(
    id: 'id-$key',
    dishName: dishDisplayName(key),
    urduName: dishDisplayName(key),
    calories: ref.calories,
    carbs: ref.carbs,
    protein: ref.protein,
    fats: ref.fats,
    nutrixKey: key,
  );
}

const lassi = ManualFood(
  id: 'id-lassi',
  dishName: 'Sweet Lassi',
  urduName: 'Meethi Lassi',
  calories: 65,
  carbs: 10.5,
  protein: 2.4,
  fats: 1.6,
);

void main() {
  test('fromJson reads the /api/foods/search shape', () {
    final food = ManualFood.fromJson({
      'id': 'abc',
      'dishName': 'Sweet Lassi',
      'urduName': 'Meethi Lassi',
      'calories': 65,
      'carbs': 10.5,
      'protein': 2.4,
      'fats': 1.6,
      'nutrixKey': null,
      'source': null,
      'matchType': null,
    });
    expect(food.id, 'abc');
    expect(food.title, 'Meethi Lassi');
    expect(food.logName, 'Sweet Lassi');
    expect(food.calories, 65.0);
    expect(food.photoDish, isNull);
  });

  test('a photo dish is logged under its photo-path display name', () {
    final food = ManualFood.fromJson({
      'id': 'x',
      'dishName': 'Mutton Chaap',
      'urduName': 'Champain',
      'calories': 1,
      'carbs': 1,
      'protein': 1,
      'fats': 1,
      'nutrixKey': 'champain',
    });
    expect(food.logName, dishDisplayName('champain'));
    expect(food.photoDish, same(dishReferenceData['champain']));
  });

  test('a plain food starts at 100 g and scales with grams', () {
    final line = ManualLogLine(lassi);
    expect(line.asksPortion, isFalse);
    expect(line.grams, kDefaultManualGrams);
    expect(line.nutrition.calories, 65);

    line.grams = 250;
    final n = line.nutrition;
    expect(n.calories, 162.5);
    expect(n.carbs, 26.3); // 26.25 rounded to 1 decimal
    expect(n.protein, 6);
    expect(n.fats, 4);
  });

  test('a photo dish starts on its medium answer', () {
    final line = ManualLogLine(photoFood('biryani'));
    expect(line.asksPortion, isTrue);
    expect(line.answer, const PortionAnswer(PortionUnit.plate, 0.5));
    expect(line.grams, 196);
    expect(line.nutrition.calories, 323.4);
  });

  test('every photo dish gives the same grams and calories as the photo path '
      'for the same answer', () {
    for (final key in dishDisplayNames.keys) {
      final ref = dishReferenceData[key]!;
      final line = ManualLogLine(photoFood(key));
      for (final tier in ['small', 'medium', 'large']) {
        final answer = ref.suggest(tier);
        line.answer = answer;
        final photo = recalculateForPortion(
          current: AnalysisResult(
            dish: key,
            weightGrams: 0,
            calories: 0,
            carbs: 0,
            protein: 0,
            fats: 0,
            methodUsed: 'photo_suggested',
            source: ref.source,
            confidence: 95,
            portionSize: tier,
            foodRatio: 0.3,
            portionType: ref.portionType,
          ),
          answer: answer,
        );
        final manual = line.nutrition;
        expect(line.grams, photo.weightGrams, reason: '$key $tier grams');
        expect(manual.calories, photo.calories, reason: '$key $tier kcal');
        expect(manual.carbs, photo.carbs, reason: '$key $tier carbs');
        expect(manual.protein, photo.protein, reason: '$key $tier protein');
        expect(manual.fats, photo.fats, reason: '$key $tier fats');
      }
    }
  });

  group('applyLastContainer (last katori/plate choice)', () {
    test('switches a katori/plate dish to the remembered container, medium amount', () {
      final line = ManualLogLine(photoFood('biryani')); // default ½ plate
      expect(line.applyLastContainer(PortionUnit.katori), isTrue);
      expect(line.answer, const PortionAnswer(PortionUnit.katori, 1));
      expect(line.suggested, line.answer);
      expect(line.grams, 196);
    });

    test('does nothing when the remembered container is already selected', () {
      final line = ManualLogLine(photoFood('biryani'));
      expect(line.applyLastContainer(PortionUnit.plate), isFalse);
      expect(line.answer, const PortionAnswer(PortionUnit.plate, 0.5));
    });

    test('never overrides an answer the user already changed', () {
      final line = ManualLogLine(photoFood('biryani'))
        ..answer = const PortionAnswer(PortionUnit.plate, 0.75)
        ..portionTouched = true;
      expect(line.applyLastContainer(PortionUnit.katori), isFalse);
      expect(line.answer, const PortionAnswer(PortionUnit.plate, 0.75));
    });

    test('ignores pieces dishes and plain foods', () {
      final jamun = ManualLogLine(photoFood('gulab_jamun'));
      expect(jamun.applyLastContainer(PortionUnit.katori), isFalse);
      expect(jamun.answer!.unit, PortionUnit.piece);
      expect(ManualLogLine(lassi).applyLastContainer(PortionUnit.plate), isFalse);
    });
  });

  test('manualTotals sums every line', () {
    final biryani = ManualLogLine(photoFood('biryani')); // 323.4
    final drink = ManualLogLine(lassi)..grams = 250; // 162.5
    final totals = manualTotals([biryani, drink]);
    expect(totals.calories, 485.9);
    expect(manualTotals(const []).calories, 0);
  });

  group('bread is counted by piece', () {
    final roti = ManualFood.fromJson({
      'id': 'r1',
      'dishName': 'Chapati/Roti',
      'urduName': 'Roti',
      'calories': 202.4,
      'carbs': 40,
      'protein': 6,
      'fats': 2,
      'nutrixKey': null,
      'pieces': {'group': 'roti', 'word': 'roti', 'small': 27, 'medium': 40, 'large': 52},
    });

    test('pieces come from the search JSON and survive toJson', () {
      expect(roti.pieces!.word, 'roti');
      expect(roti.pieces!.gramsFor('large'), 52);
      final again = ManualFood.fromJson(roti.toJson());
      expect(again.pieces!.small, 27);
    });

    test('a plain food has no pieces', () {
      final lassi = ManualFood.fromJson({
        'dishName': 'Sweet Lassi',
        'urduName': 'Meethi Lassi',
        'calories': 65,
        'carbs': 10,
        'protein': 2,
        'fats': 1,
      });
      expect(lassi.pieces, isNull);
      expect(lassi.toJson().containsKey('pieces'), isFalse);
      final line = ManualLogLine(lassi);
      expect(line.countsPieces, isFalse);
      expect(line.logPortionType, isNull);
      expect(line.logConfirmedPortion, isNull);
    });

    test('grams = count x one piece of the size; log JSON keeps both', () {
      final line = ManualLogLine(roti);
      expect(line.countsPieces, isTrue);
      expect(line.grams, 40); // 1 medium
      line
        ..pieceCount = 3
        ..pieceSize = 'small';
      expect(line.grams, 81);
      expect(line.nutrition.calories, 163.9);
      expect(line.piecesLabel, '3 small roti');
      expect(line.logPortionType, 'pieces');
      expect(line.logConfirmedPortion, {'unit': 'piece', 'amount': 3, 'grams': 81, 'size': 'small'});
    });
  });

  group('a drink is counted by cup or glass', () {
    final lassi = ManualFood.fromJson({
      'id': 'l1',
      'dishName': 'Sweet Lassi / Meethi Lassi',
      'urduName': 'Meethi Lassi',
      'calories': 65,
      'carbs': 10.5,
      'protein': 2.4,
      'fats': 1.6,
      'servings': {'container': 'glass', 'gramsPerMl': 1.0313, 'small': 129, 'medium': 258, 'large': 387},
    });

    test('servings come from the search JSON and survive toJson', () {
      expect(lassi.servings!.container, 'glass');
      expect(ManualFood.fromJson(lassi.toJson()).servings!.large, 387);
    });

    test('grams = glasses x one glass of the size; log JSON keeps both', () {
      final line = ManualLogLine(lassi);
      expect(line.countsServings, isTrue);
      expect(line.countsPieces, isFalse);
      expect(line.grams, 258);
      expect(line.servingsLabel, '1 medium glass ≈ 250 ml');
      line
        ..pieceCount = 2
        ..pieceSize = 'large';
      expect(line.grams, 774);
      expect(line.nutrition.calories, 503.1);
      expect(line.servingsLabel, '2 large glasses ≈ 750 ml');
      expect(line.logPortionType, 'drink');
      expect(line.logConfirmedPortion, {'unit': 'glass', 'amount': 2, 'grams': 774, 'size': 'large'});
    });
  });
}
