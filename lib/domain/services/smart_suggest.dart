import 'dart:math' as math;

import '../models/enums.dart';
import 'category_input.dart';
import 'merchant_learning.dart';

export 'category_input.dart';

/// Guesses a category from the note text.
///
/// Strategy (pure + testable):
/// 0. Learned: explicit user corrections for this merchant win (highest).
/// 1. Habit: exact normalized note match in recent history.
/// 2. Keywords: longest keyword contained in the note wins
///    (categories carry comma-separated keywords, e.g. Food: "swiggy,zomato").
/// 3. Category-name tokens as a weaker signal.
/// Returns null when nothing sensible is found.
class SmartSuggest {
  SmartSuggest._();

  static int? guessCategory({
    required String note,
    required CategoryKind kind,
    required List<CategoryInput> categories,
    required List<(String, int)> recentNotes,
    Map<String, Map<int, int>>? learned,
  }) {
    final n = _norm(note);
    if (n.isEmpty) return null;

    // 0. Learned — explicit user correction, highest priority. It beats habit
    //    and keywords because the user deliberately told us the merchant's
    //    category; a later re-correction shifts the weighted counts.
    if (learned != null && learned.isNotEmpty) {
      final key = MerchantLearningModel.keyFor(note, categories);
      final learnedId =
          MerchantLearningModel.bestCategoryFor(learned, key, kind, categories);
      if (learnedId != null) return learnedId;
    }

    // 1. Habit — same note text before.
    for (final (rawNote, cid) in recentNotes) {
      if (_norm(rawNote) == n) return cid;
    }

    // 2. Keyword / name containment.
    int? best;
    var bestScore = 0;
    for (final c in categories) {
      if (c.kind != kind) continue;
      for (final kw in c.keywords.split(',')) {
        final k = _norm(kw);
        if (k.isEmpty) continue;
        final score = _matchScore(n, k);
        if (score > bestScore) {
          best = c.id;
          bestScore = score;
        }
      }
      final nameTok = _norm(c.name);
      final nameScore = _matchScore(n, nameTok);
      if (nameScore > bestScore) {
        best = c.id;
        bestScore = nameScore;
      }
    }
    return best;
  }

  /// Longer matches are stronger; require at least 3 chars of overlap so
  /// short notes don't match everything.
  static int _matchScore(String note, String token) {
    if (token.length < 3) return 0;
    if (note.contains(token) || token.contains(note)) {
      return math.min(token.length, 64);
    }
    return 0;
  }

  static String _norm(String s) =>
      s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
}
