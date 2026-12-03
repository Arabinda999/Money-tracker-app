import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/services/merchant_learning.dart';
import 'package:arabinda_money/domain/services/smart_suggest.dart';

void main() {
  final cats = <CategoryInput>[
    const CategoryInput(1, 'Food', CategoryKind.expense, 'swiggy,zomato,restaurant'),
    const CategoryInput(2, 'Transport', CategoryKind.expense, 'uber,ola,auto'),
    const CategoryInput(3, 'Movies', CategoryKind.expense, 'pvr,bookmyshow,cinema'),
    const CategoryInput(4, 'Groceries', CategoryKind.expense, 'bigbasket order,zepto'),
    const CategoryInput(5, 'Salary', CategoryKind.income, 'salary,paycheck'),
  ];

  group('keyFor', () {
    test('longest matching keyword becomes the key', () {
      expect(MerchantLearningModel.keyFor('swiggy order #1234', cats), 'swiggy');
      expect(
        MerchantLearningModel.keyFor('bigbasket order for veggies', cats),
        'bigbasket order',
      );
    });

    test('full normalized note is the key when no keyword matches', () {
      expect(MerchantLearningModel.keyFor('rent paid', cats), 'rent paid');
      expect(MerchantLearningModel.keyFor('salary', cats), 'salary');
    });

    test('normalization is case/space insensitive', () {
      expect(MerchantLearningModel.keyFor('  Swiggy   DINNER ', cats), 'swiggy');
    });

    test('short keywords never become the key on their own', () {
      const tiny = [CategoryInput(9, 'Misc', CategoryKind.expense, 'at,in')];
      expect(MerchantLearningModel.keyFor('batman movie night', tiny),
          'batman movie night');
    });

    test('empty note yields an empty key', () {
      expect(MerchantLearningModel.keyFor('', cats), '');
      expect(MerchantLearningModel.keyFor('   ', cats), '');
    });
  });

  group('recordCorrection', () {
    test('creates an entry and bumps the count', () {
      final map = <String, Map<int, int>>{};
      MerchantLearningModel.recordCorrection(map, 'swiggy', 3);
      MerchantLearningModel.recordCorrection(map, 'swiggy', 3);
      MerchantLearningModel.recordCorrection(map, 'swiggy', 1);
      expect(map, {'swiggy': {3: 2, 1: 1}});
    });

    test('empty key or bad id is a no-op', () {
      final map = <String, Map<int, int>>{};
      MerchantLearningModel.recordCorrection(map, '', 1);
      MerchantLearningModel.recordCorrection(map, 'swiggy', 0);
      expect(map, isEmpty);
    });
  });

  group('bestCategoryFor', () {
    test('highest weight wins', () {
      final map = {'swiggy': {1: 1, 3: 3}};
      expect(
        MerchantLearningModel.bestCategoryFor(map, 'swiggy',
            CategoryKind.expense, cats),
        3,
      );
    });

    test('kind mismatch is filtered out', () {
      // "salary" is learned toward income 5; an expense query must ignore it.
      final map = {'salary': {5: 1}};
      expect(
        MerchantLearningModel.bestCategoryFor(
            map, 'salary', CategoryKind.expense, cats),
        isNull,
      );
      expect(
        MerchantLearningModel.bestCategoryFor(
            map, 'salary', CategoryKind.income, cats),
        5,
      );
    });

    test('tie breaks toward the higher category id', () {
      final map = {'swiggy': {1: 2, 3: 2}};
      expect(
        MerchantLearningModel.bestCategoryFor(map, 'swiggy',
            CategoryKind.expense, cats),
        3,
      );
    });

    test('unknown key or category returns null', () {
      final map = {'swiggy': {99: 1}};
      expect(
        MerchantLearningModel.bestCategoryFor(
            map, 'swiggy', CategoryKind.expense, cats),
        isNull,
      );
      expect(
        MerchantLearningModel.bestCategoryFor(
            map, 'nope', CategoryKind.expense, cats),
        isNull,
      );
      expect(
        MerchantLearningModel.bestCategoryFor(
            const {}, 'swiggy', CategoryKind.expense, cats),
        isNull,
      );
    });
  });

  group('hasWinner', () {
    test('true only when a winner exists for the note/kind', () {
      final map = {'swiggy': {1: 1}};
      expect(MerchantLearningModel.hasWinner(map, 'swiggy lunch',
          CategoryKind.expense, cats), isTrue);
      expect(MerchantLearningModel.hasWinner(map, 'swiggy lunch',
          CategoryKind.income, cats), isFalse);
      expect(MerchantLearningModel.hasWinner(const {}, 'swiggy lunch',
          CategoryKind.expense, cats), isFalse);
    });
  });

  group('encode/decode', () {
    test('round-trips the full mapping', () {
      final map = {
        'swiggy': {1: 2, 3: 1},
        'rent': {2: 1},
      };
      final decoded = MerchantLearningModel.decode(MerchantLearningModel.encode(map));
      expect(decoded, map);
    });

    test('malformed payloads return null', () {
      expect(MerchantLearningModel.decode(''), isNull);
      expect(MerchantLearningModel.decode('{not json'), isNull);
      expect(MerchantLearningModel.decode('[1,2,3]'), isNull);
    });

    test('bad rows are dropped, good rows survive', () {
      final decoded = MerchantLearningModel.decode(
        '{"swiggy":{"1":2,"bad":"x","3":0},"rent":{"2":1},"broken":"nope"}',
      );
      expect(decoded, {'swiggy': {1: 2}, 'rent': {2: 1}});
    });
  });

  group('cap', () {
    test('no-op when at or under the limit', () {
      final map = {'a': {1: 1}};
      expect(MerchantLearningModel.cap(map), map);
    });

    test('drops the lowest-weight keys over the limit', () {
      final map = {
        for (var i = 0; i <= MerchantLearningModel.maxKeys; i++)
          'k${i.toString().padLeft(3, '0')}': {1: 1},
      };
      final capped = MerchantLearningModel.cap(map);
      expect(capped, hasLength(MerchantLearningModel.maxKeys));
      expect(capped.containsKey('k000'), isFalse); // lowest key dropped
      expect(capped.containsKey('k001'), isTrue);
    });
  });

  group('SmartSuggest learned priority', () {
    final learned = {'swiggy': {3: 1}}; // user corrected swiggy → Movies(3)

    int? guess(String note,
        {CategoryKind kind = CategoryKind.expense,
        List<(String, int)> recent = const [],
        Map<String, Map<int, int>>? learnedMap}) {
      return SmartSuggest.guessCategory(
        note: note,
        kind: kind,
        categories: cats,
        recentNotes: recent,
        learned: learnedMap,
      );
    }

    test('learned beats habit and keyword', () {
      // "swiggy" is a Food keyword and the habit filed it under Food(1),
      // but the explicit correction says Movies(3) — learned wins.
      expect(
        guess('swiggy dinner',
            recent: const [('swiggy dinner', 1)], learnedMap: learned),
        3,
      );
    });

    test('learned kind mismatch falls through to keyword', () {
      // Learned maps swiggy → Movies(expense); an income query can't use it,
      // so it falls through to the passive guess (null here).
      expect(
        guess('swiggy dinner', kind: CategoryKind.income, learnedMap: learned),
        isNull,
      );
    });

    test('no learned map leaves the existing strategy unchanged', () {
      expect(guess('swiggy dinner'), 1);
      expect(guess('swiggy dinner', recent: const [('swiggy dinner', 3)]), 3);
    });

    test('re-correction shifts the learned winner by weight', () {
      final map = {'swiggy': {3: 1}};
      MerchantLearningModel.recordCorrection(map, 'swiggy', 1);
      MerchantLearningModel.recordCorrection(map, 'swiggy', 1);
      expect(guess('swiggy lunch', learnedMap: map), 1); // Food now wins
    });

    test('longer learned key still matches via the merchant keyword', () {
      // Correction recorded against a longer note still keys on "swiggy".
      final map = <String, Map<int, int>>{};
      final key = MerchantLearningModel.keyFor('swiggy order #1234', cats);
      MerchantLearningModel.recordCorrection(map, key, 3);
      expect(guess('swiggy lunch', learnedMap: map), 3);
    });
  });
}
