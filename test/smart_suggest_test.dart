import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/services/smart_suggest.dart';

void main() {
  final cats = <CategoryInput>[
    const CategoryInput(1, 'Food', CategoryKind.expense, 'swiggy,zomato,restaurant'),
    const CategoryInput(2, 'Transport', CategoryKind.expense, 'uber,ola,auto'),
    const CategoryInput(3, 'Movies', CategoryKind.expense, 'pvr,bookmyshow,cinema'),
    const CategoryInput(4, 'Groceries', CategoryKind.expense, 'bigbasket order,zepto'),
    const CategoryInput(5, 'Salary', CategoryKind.income, 'salary,paycheck'),
  ];

  int? guess(String note, {CategoryKind kind = CategoryKind.expense,
      List<(String, int)> recent = const []}) {
    return SmartSuggest.guessCategory(
      note: note,
      kind: kind,
      categories: cats,
      recentNotes: recent,
    );
  }

  test('keyword containment suggests a category', () {
    expect(guess('swiggy dinner'), 1);
    expect(guess('uber to office'), 2);
    expect(guess('bookmyshow ticket'), 3);
  });

  test('matching is case/space insensitive', () {
    expect(guess('  Swiggy   DINNER '), 1);
  });

  test('exact note habit beats keyword', () {
    // Same note text filed under Movies (id 3) before — habit wins even
    // though "swiggy" is a Food keyword.
    expect(guess('swiggy dinner',
        recent: const [('swiggy dinner', 3)]), 3);
  });

  test('longer keyword wins over shorter', () {
    // "bigbasket order" (13 chars) should beat the generic "auto" hint etc.
    expect(guess('bigbasket order for veggies'), 4);
  });

  test('kind mismatch yields null — no cross-kind leakage', () {
    expect(guess('salary credited'), null); // salary is an income category
    expect(guess('salary credited', kind: CategoryKind.income), 5);
  });

  test('no match returns null', () {
    expect(guess('random gift wrap'), null);
    expect(guess(''), null);
  });

  test('very short keywords never match on their own', () {
    const tiny = [CategoryInput(9, 'Misc', CategoryKind.expense, 'at,in')];
    expect(
      SmartSuggest.guessCategory(
        note: 'batman movie night',
        kind: CategoryKind.expense,
        categories: tiny,
        recentNotes: const [],
      ),
      null,
    );
  });

  test('keyword is matched inside the note, not only equal', () {
    expect(guess('paid 120 auto fare'), 2);
  });
}
