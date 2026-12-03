import '../models/enums.dart';

/// Minimal category view used by the suggester (decouples it from drift).
class CategoryInput {
  final int id;
  final String name;
  final CategoryKind kind;
  final String keywords;
  const CategoryInput(this.id, this.name, this.kind, this.keywords);
}
