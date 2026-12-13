import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/models/analysis_result.dart';

void main() {
  test('dishReferenceData covers exactly the same 46 dishes as dishDisplayNames', () {
    expect(dishReferenceData.keys.toSet(), dishDisplayNames.keys.toSet());
    expect(dishReferenceData.length, 46);
    // The legacy key still has a display name, but is not offered/predicted.
    expect(dishDisplayNames.containsKey('mutton_chops'), isFalse);
    expect(dishDisplayName('mutton_chops'), 'Mutton Chops');
    expect(dishDisplayName('biryani'), 'Biryani');
    expect(dishDisplayName('unknown_key'), 'unknown_key');
  });

  test('every dish matches NutriX_Dish_Data_Final.csv (per_100g, portion type, units)', () {
    final csv = File('../NutriX_Dish_Data_Final.csv');
    if (!csv.existsSync()) {
      markTestSkipped('CSV not present at the repo root');
      return;
    }
    final lines = const LineSplitter().convert(csv.readAsStringSync());
    final header = _splitCsvLine(lines.first.replaceFirst('﻿', ''));
    var checked = 0;
    for (final line in lines.skip(1).where((l) => l.trim().isNotEmpty)) {
      final cells = _splitCsvLine(line);
      final row = {for (var i = 0; i < header.length; i++) header[i]: cells[i]};
      if (row['key'] == 'other') continue;
      final ref = dishReferenceData[row['key']]!;
      expect(dishDisplayNames[row['key']], row['display']);
      expect(ref.calories, double.parse(row['kcal_100g']!));
      expect(ref.carbs, double.parse(row['carbs_100g']!));
      expect(ref.protein, double.parse(row['protein_100g']!));
      expect(ref.fats, double.parse(row['fat_100g']!));
      expect(ref.source, row['source']);
      expect(ref.portionType, row['portion_type']);
      expect(ref.defaultContainer, row['default_container']!.isEmpty ? null : row['default_container']);
      double? unit(String col) => row[col]!.trim().isEmpty ? null : double.parse(row[col]!);
      expect(ref.gramsPerPiece, unit('grams_per_piece'));
      expect(ref.gramsPerKatori, unit('grams_per_katori'));
      expect(ref.gramsPerChamach, unit('grams_per_chamach'));
      checked++;
    }
    expect(checked, 46);
  });

  group('portion question', () {
    test('suggest() follows the tier table per question type', () {
      final jamun = dishReferenceData['gulab_jamun']!; // pieces, 45g
      expect(jamun.suggest('small'), const PortionAnswer(PortionUnit.piece, 1));
      expect(jamun.suggest('large'), const PortionAnswer(PortionUnit.piece, 2));

      final chutney = dishReferenceData['hari_chutney']!; // chamach, 15g
      expect(chutney.suggest('large'), const PortionAnswer(PortionUnit.chamach, 2));

      final nihari = dishReferenceData['nihari']!; // katori, default katori
      expect(nihari.suggest('small'), const PortionAnswer(PortionUnit.katori, 0.5));
      expect(nihari.suggest('large'), const PortionAnswer(PortionUnit.katori, 1.5));
      expect(
        nihari.suggest('medium', container: PortionUnit.plate),
        const PortionAnswer(PortionUnit.plate, 0.5),
      );

      final biryani = dishReferenceData['biryani']!; // katori, default plate
      expect(biryani.suggest('small'), const PortionAnswer(PortionUnit.plate, 0.25));
      expect(
        biryani.suggest('medium', container: PortionUnit.katori),
        const PortionAnswer(PortionUnit.katori, 1),
      );
    });

    test('grams: pieces x piece, katori x katori, plate = kPlateInKatori x katori', () {
      final nihari = dishReferenceData['nihari']!; // 240 g / katori
      expect(nihari.gramsFor(const PortionAnswer(PortionUnit.katori, 1.5)), 360);
      expect(nihari.gramsFor(const PortionAnswer(PortionUnit.plate, 0.25)), 240 * kPlateInKatori / 4);
      expect(nihari.gramsPerPlate, 480);
      expect(dishReferenceData['boiled_egg']!.gramsFor(const PortionAnswer(PortionUnit.piece, 2)), 100);
      expect(
        dishReferenceData['hari_chutney']!.gramsFor(const PortionAnswer(PortionUnit.chamach, 3)),
        45,
      );
    });

    test('medium/small/large portion grams follow the 50% / 150% rule', () {
      final biryani = dishReferenceData['biryani']!; // ½ plate of 392 g
      expect(biryani.mediumPortionG, 196);
      expect(biryani.smallPortionG, 98);
      expect(biryani.largePortionG, 294);
    });

    test('labels', () {
      expect(const PortionAnswer(PortionUnit.katori, 1.5).label, '1½ katori');
      expect(const PortionAnswer(PortionUnit.plate, 0.25).label, '¼ plate');
      expect(const PortionAnswer(PortionUnit.plate, 1).label, 'Poori plate');
      expect(const PortionAnswer(PortionUnit.piece, 1).label, '1 piece');
      expect(const PortionAnswer(PortionUnit.piece, 2.5).label, '2½ pieces');
      expect(const PortionAnswer(PortionUnit.chamach, 2).label, '2 chamach');
    });

    test('fromSuggestionJson reads all three shapes', () {
      expect(
        PortionAnswer.fromSuggestionJson({'pieces': 2}),
        const PortionAnswer(PortionUnit.piece, 2),
      );
      expect(
        PortionAnswer.fromSuggestionJson({'chamach': 1}),
        const PortionAnswer(PortionUnit.chamach, 1),
      );
      expect(
        PortionAnswer.fromSuggestionJson({'container': 'plate', 'amount': 0.75}),
        const PortionAnswer(PortionUnit.plate, 0.75),
      );
      expect(PortionAnswer.fromSuggestionJson(null), isNull);
      expect(PortionAnswer.fromSuggestionJson({'container': 'bowl', 'amount': 1}), isNull);
    });
  });

  group('fromJson', () {
    test('a normal response parses is_recognized/low_confidence', () {
      final r = AnalysisResult.fromJson({
        'dish': 'biryani',
        'is_recognized': true,
        'weight_grams': 300,
        'calories': 495.0,
        'carbs': 60.0,
        'protein': 27.0,
        'fats': 18.0,
        'method_used': 'plate_calibrated',
        'source': 'secondary_estimate',
        'confidence': 92.4,
        'portion_size': 'medium',
        'food_ratio': 0.22,
      });
      expect(r.isRecognized, isTrue);
      expect(r.lowConfidence, isFalse);
      expect(r.message, isNull);
    });

    test('low_confidence: true is carried through', () {
      final r = AnalysisResult.fromJson({
        'dish': 'biryani',
        'is_recognized': true,
        'weight_grams': 300,
        'calories': 495.0,
        'carbs': 60.0,
        'protein': 27.0,
        'fats': 18.0,
        'method_used': 'estimated',
        'source': 'secondary_estimate',
        'confidence': 55.0,
        'portion_size': 'medium',
        'food_ratio': 0.22,
        'low_confidence': true,
      });
      expect(r.lowConfidence, isTrue);
    });

    test('an "other" response parses as unrecognized with a message and zeroed numbers', () {
      final r = AnalysisResult.fromJson({
        'dish': 'other',
        'is_recognized': false,
        'message': 'Yeh khana humari supported 10 dishes mein se nahi hai.',
      });
      expect(r.isRecognized, isFalse);
      expect(r.dish, 'other');
      expect(r.message, contains('supported 10 dishes'));
      expect(r.weightGrams, 0);
      expect(r.calories, 0);
    });

    test('a legacy response with no is_recognized key defaults to recognized', () {
      final r = AnalysisResult.fromJson({
        'dish': 'biryani',
        'weight_grams': 300,
        'calories': 495.0,
        'carbs': 60.0,
        'protein': 27.0,
        'fats': 18.0,
        'method_used': 'estimated',
        'source': 'secondary_estimate',
        'confidence': 92.4,
        'portion_size': 'medium',
        'food_ratio': 0.22,
      });
      expect(r.isRecognized, isTrue);
    });

    test('parses the portion keys, alternative_dish, mask_uncertain and plate_detected', () {
      final r = AnalysisResult.fromJson({
        'dish': 'biryani',
        'is_recognized': true,
        'weight_grams': 98,
        'calories': 161.7,
        'carbs': 19.6,
        'protein': 8.8,
        'fats': 5.9,
        'method_used': 'photo_suggested',
        'source': 'existing app value (reference_data.py)',
        'confidence': 88.0,
        'portion_size': 'small',
        'food_ratio': 0.31,
        'plate_detected': true,
        'portion_type': 'katori',
        'portion_suggestion': {'container': 'plate', 'amount': 0.25},
        'portion_units': {'katori': 196.0, 'plate': 392.0},
        'low_confidence': true,
        'alternative_dish': 'pulao',
        'mask_uncertain': true,
      });
      expect(r.portionType, 'katori');
      expect(r.portionSuggestion, const PortionAnswer(PortionUnit.plate, 0.25));
      expect(r.portionUnits, {'katori': 196.0, 'plate': 392.0});
      expect(r.alternativeDish, 'pulao');
      expect(r.maskUncertain, isTrue);
      expect(r.plateDetected, isTrue);
    });

    test('an "other" response carries its suggestions', () {
      final r = AnalysisResult.fromJson({
        'dish': 'other',
        'is_recognized': false,
        'message': 'nope',
        'suggestions': ['biryani', 'pulao'],
      });
      expect(r.suggestions, ['biryani', 'pulao']);
    });
  });

  group('recalculateForDish', () {
    const original = AnalysisResult(
      dish: 'biryani',
      weightGrams: 300,
      calories: 495,
      carbs: 60,
      protein: 27,
      fats: 18,
      methodUsed: 'plate_calibrated',
      source: 'secondary_estimate',
      confidence: 92.4,
      portionSize: 'medium',
      foodRatio: 0.22,
    );

    test('keeps the photo tier, methodUsed, confidence and foodRatio', () {
      final result = recalculateForDish(current: original, newDish: 'aloo_gobi');

      expect(result.methodUsed, original.methodUsed);
      expect(result.confidence, original.confidence);
      expect(result.portionSize, original.portionSize);
      expect(result.foodRatio, original.foodRatio);
    });

    test('uses the new dish\'s own medium suggestion for the grams and macros', () {
      // aloo_gobi: katori dish (240 g), medium = 1 katori. per_100g 125/15/3/6.
      final result = recalculateForDish(current: original, newDish: 'aloo_gobi');

      expect(result.dish, 'aloo_gobi');
      expect(result.portionType, 'katori');
      expect(result.portionSuggestion, const PortionAnswer(PortionUnit.katori, 1));
      expect(result.weightGrams, 240);
      expect(result.calories, 300.0);
      expect(result.carbs, 36.0);
      expect(result.protein, 7.2);
      expect(result.fats, 14.4);
    });

    test('a katori dish can be suggested in the user\'s last container', () {
      final result = recalculateForDish(
        current: original,
        newDish: 'aloo_gobi',
        container: PortionUnit.plate,
      );
      expect(result.portionSuggestion, const PortionAnswer(PortionUnit.plate, 0.5));
      expect(result.weightGrams, 240); // ½ x (2 x 240)
    });

    test('a pieces dish gets pieces, and the new dish\'s source', () {
      // chicken_wings: 34 g / piece, medium = 1 piece. per_100g 290 kcal.
      final result = recalculateForDish(current: original, newDish: 'chicken_wings');

      expect(result.source, 'existing app value (reference_data.py)');
      expect(result.portionSuggestion, const PortionAnswer(PortionUnit.piece, 1));
      expect(result.weightGrams, 34);
      expect(result.calories, 98.6);
      expect(result.protein, 9.1);
      expect(result.fats, 6.6);
    });

    test('an unrecognized dish key returns the original result unchanged', () {
      final result = recalculateForDish(current: original, newDish: 'not_a_real_dish');
      expect(result, same(original));
    });

    test('correcting an unrecognized ("other") result falls back to the dish medium portion', () {
      const other = AnalysisResult(
        dish: 'other',
        weightGrams: 0,
        calories: 0,
        carbs: 0,
        protein: 0,
        fats: 0,
        methodUsed: 'estimated',
        source: 'secondary_estimate',
        confidence: 0,
        portionSize: 'medium',
        foodRatio: 0,
        isRecognized: false,
        message: 'nope',
      );

      final result = recalculateForDish(current: other, newDish: 'gulab_jamun');

      // gulab_jamun medium = 1 piece of 45 g, per_100g 320 kcal -> 144.
      expect(result.isRecognized, isTrue);
      expect(result.weightGrams, 45);
      expect(result.portionSize, 'medium');
      expect(result.calories, 144.0);
      expect(result.message, isNull);
    });
  });

  group('recalculateForPortion', () {
    test('recomputes grams and macros from the answer, keeping the suggestion', () {
      final result = recalculateForPortion(
        current: dummyAnalysisResult, // biryani, ½ plate = 196 g
        answer: const PortionAnswer(PortionUnit.katori, 1.5),
      );
      expect(result.weightGrams, 294); // 1.5 x 196
      expect(result.calories, 485.1); // 165 x 2.94
      expect(result.portionSuggestion, dummyAnalysisResult.portionSuggestion);
      expect(result.portionSize, dummyAnalysisResult.portionSize);
      expect(result.dish, 'biryani');
    });
  });

  group('plateDetected', () {
    test('uses plate_detected when ml_service sends it', () {
      const result = AnalysisResult(
        dish: 'biryani',
        weightGrams: 196,
        calories: 323.4,
        carbs: 39.2,
        protein: 17.6,
        fats: 11.8,
        methodUsed: 'photo_suggested',
        source: 'x',
        confidence: 92.4,
        portionSize: 'medium',
        foodRatio: 0.22,
        plateDetectedFlag: true,
      );
      expect(result.plateDetected, isTrue);
    });

    test('is true when methodUsed is plate_calibrated', () {
      const result = AnalysisResult(
        dish: 'biryani',
        weightGrams: 300,
        calories: 495,
        carbs: 60,
        protein: 27,
        fats: 18,
        methodUsed: 'plate_calibrated',
        source: 'secondary_estimate',
        confidence: 92.4,
        portionSize: 'medium',
        foodRatio: 0.22,
      );
      expect(result.plateDetected, isTrue);
    });

    test('is false when methodUsed is estimated', () {
      const result = AnalysisResult(
        dish: 'biryani',
        weightGrams: 300,
        calories: 495,
        carbs: 60,
        protein: 27,
        fats: 18,
        methodUsed: 'estimated',
        source: 'secondary_estimate',
        confidence: 92.4,
        portionSize: 'medium',
        foodRatio: 0.22,
      );
      expect(result.plateDetected, isFalse);
    });
  });
}

/// Minimal CSV line splitter (quoted fields may contain commas and "").
List<String> _splitCsvLine(String line) {
  final cells = <String>[];
  final buffer = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (inQuotes) {
      if (c == '"' && i + 1 < line.length && line[i + 1] == '"') {
        buffer.write('"');
        i++;
      } else if (c == '"') {
        inQuotes = false;
      } else {
        buffer.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == ',') {
      cells.add(buffer.toString());
      buffer.clear();
    } else {
      buffer.write(c);
    }
  }
  cells.add(buffer.toString());
  return cells;
}
