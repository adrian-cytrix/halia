import 'package:equatable/equatable.dart';

class ExpenseCategory extends Equatable {
  final String id;
  final String name;
  final String iconKey;
  final int colorHex;

  /// Left out of the pickers; records already in it keep it.
  final bool hidden;

  const ExpenseCategory({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.colorHex,
    this.hidden = false,
  });

  ExpenseCategory copyWith({
    String? name,
    String? iconKey,
    int? colorHex,
    bool? hidden,
  }) => ExpenseCategory(
    id: id,
    name: name ?? this.name,
    iconKey: iconKey ?? this.iconKey,
    colorHex: colorHex ?? this.colorHex,
    hidden: hidden ?? this.hidden,
  );

  @override
  List<Object?> get props => [id, name, iconKey, colorHex, hidden];
}

/// Built-in categories with the user's changes laid over them (same id),
/// then the user's own categories.
List<ExpenseCategory> mergeCategories(
  List<ExpenseCategory> builtIn,
  List<ExpenseCategory> saved,
) {
  final byId = {for (final c in saved) c.id: c};
  final builtInIds = {for (final c in builtIn) c.id};
  return [
    for (final c in builtIn) byId[c.id] ?? c,
    for (final c in saved)
      if (!builtInIds.contains(c.id)) c,
  ];
}
