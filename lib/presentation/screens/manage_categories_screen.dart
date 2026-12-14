import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:uuid/uuid.dart';

import '../../data/core/categories_data.dart';
import '../../data/core/income_categories_data.dart';
import '../../domain/models/category.dart';
import '../bloc/category/category_bloc.dart';
import '../bloc/category/category_event.dart';
import '../bloc/expense/expense_bloc.dart';
import '../bloc/income/income_bloc.dart';
import '../bloc/income/income_category_bloc.dart';
import '../icons.dart';
import '../theme/halia_theme.dart';
import '../widgets/color_swatches.dart';
import '../widgets/lookups.dart';

enum CategoryKind { expense, income }

/// Lists the categories of one [kind]. Every one can be edited (name,
/// icon, colour) or hidden from the pickers; built-in ones can be put back
/// as they came, and your own can be deleted once no record uses them.
class ManageCategoriesScreen extends StatelessWidget {
  const ManageCategoriesScreen({super.key, required this.kind});

  final CategoryKind kind;

  bool get _income => kind == CategoryKind.income;

  @override
  Widget build(BuildContext context) {
    final categories = _income
        ? watchIncomeCategories(context)
        : watchExpenseCategories(context);
    final defaults = {
      for (final c
          in _income
              ? IncomeCategoriesData.defaultCategories
              : CategoriesData.defaultCategories)
        c.id: c,
    };
    // How many records use each category, so one in use is never deleted.
    final uses = <String, int>{};
    if (_income) {
      final s = context.watch<IncomeBloc>().state;
      if (s is IncomeLoaded) {
        for (final i in s.incomes) {
          uses.update(i.categoryId, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    } else {
      final s = context.watch<ExpenseBloc>().state;
      if (s is ExpenseLoaded) {
        for (final e in s.expenses) {
          uses.update(e.categoryId, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    final shown = [
      for (final c in categories)
        if (!c.hidden) c,
    ];
    final hidden = [
      for (final c in categories)
        if (c.hidden) c,
    ];

    void save(ExpenseCategory c) => _income
        ? context.read<IncomeCategoryBloc>().add(AddCustomIncomeCategory(c))
        : context.read<CategoryBloc>().add(AddCustomCategory(c));

    void remove(String id) => _income
        ? context.read<IncomeCategoryBloc>().add(DeleteCustomIncomeCategory(id))
        : context.read<CategoryBloc>().add(DeleteCustomCategory(id));

    final icons = _income
        ? IncomeCategoriesData.availableIcons
        : CategoriesData.availableIcons;

    void edit(ExpenseCategory? c) => showMinimalBottomSheet<void>(
      context,
      title: c == null ? 'New category' : 'Edit ${c.name}',
      builder: (_) => _CategoryForm(
        icons: icons,
        initial: c,
        builtIn: c == null ? null : defaults[c.id],
        uses: c == null ? 0 : uses[c.id] ?? 0,
        onSave: save,
        onRemove: remove,
      ),
    );

    MinimalListTile tile(ExpenseCategory c) {
      final n = uses[c.id] ?? 0;
      final changed = defaults[c.id] != null && defaults[c.id] != c;
      return MinimalListTile(
        title: c.name,
        subtitle: [
          if (defaults.containsKey(c.id))
            changed ? 'Built in, edited' : 'Built in',
          n == 1 ? '1 record' : '$n records',
        ].join(' · '),
        icon: iconForKey(c.iconKey),
        iconColor: HaliaTheme.user(c.colorHex),
        chevron: true,
        onTap: () => edit(c),
      );
    }

    return MinimalScaffold(
      topBar: MinimalAppBar(
        title: _income ? 'Income categories' : 'Expense categories',
        actions: [
          MinimalIconButton(
            LucideIcons.plus,
            label: 'New category',
            onPressed: () => edit(null),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: MinimalInsets.horizontal16Vertical12,
            child: Text(
              'Tap a category to rename it, change its icon or colour, or '
              'hide it.',
              style: context.minimalTheme.text.caption,
            ),
          ),
          MinimalSectionHeader('Active', count: '${shown.length}'),
          MinimalListSection(children: [for (final c in shown) tile(c)]),
          if (hidden.isNotEmpty) ...[
            MinimalSectionHeader('Hidden', count: '${hidden.length}'),
            MinimalListSection(children: [for (final c in hidden) tile(c)]),
          ],
          const MinimalGap(MinimalSpacing.s24),
        ],
      ),
    );
  }
}

class _CategoryForm extends HookWidget {
  const _CategoryForm({
    required this.icons,
    required this.onSave,
    required this.onRemove,
    this.initial,
    this.builtIn,
    this.uses = 0,
  });

  final List<Map<String, String>> icons;
  final ExpenseCategory? initial;

  /// The built-in category as it came, when editing one.
  final ExpenseCategory? builtIn;

  /// Records in this category.
  final int uses;
  final ValueChanged<ExpenseCategory> onSave;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final name = useTextEditingController(text: initial?.name ?? '');
    final iconKey = useState(initial?.iconKey ?? icons.first['key']!);
    final color = useState(initial?.colorHex ?? HaliaTheme.userColors.first);
    final hidden = useState(initial?.hidden ?? false);
    final nameError = useState<String?>(null);
    final iconOptions = [
      ...icons,
      if (!icons.any((i) => i['key'] == iconKey.value))
        {'key': iconKey.value, 'label': 'Current'},
    ];

    void save() {
      final n = name.text.trim();
      if (n.isEmpty) {
        nameError.value = 'Enter a name';
        return;
      }
      onSave(
        ExpenseCategory(
          id: initial?.id ?? const Uuid().v4(),
          name: n,
          iconKey: iconKey.value,
          colorHex: color.value,
          hidden: hidden.value,
        ),
      );
      context.pop();
    }

    Future<void> delete() async {
      final c = initial!;
      if (uses > 0) {
        await showMinimalDialog<bool>(
          context,
          builder: (_) => MinimalDialog(
            title: "Can't delete ${c.name}",
            message:
                '${uses == 1 ? '1 record uses' : '$uses records use'} it. '
                'Turn on "Hide from lists" instead: those records keep the '
                'category, and you just stop seeing it when adding new ones.',
            confirmLabel: 'OK',
          ),
        );
        return;
      }
      final ok =
          await showMinimalDialog<bool>(
            context,
            builder: (_) => MinimalDialog(
              title: 'Delete ${c.name}?',
              message: 'No records use it.',
              confirmLabel: 'Delete',
              cancelLabel: 'Keep',
              destructive: true,
            ),
          ) ??
          false;
      if (ok && context.mounted) {
        onRemove(c.id);
        context.pop();
      }
    }

    final edited = builtIn != null && initial != builtIn;

    return MinimalForm(
      onSubmit: save,
      child: MinimalFormSection(
        children: [
          MinimalTextField(
            label: 'Name',
            controller: name,
            autofocus: initial == null,
            error: nameError.value,
            onChanged: (_) => nameError.value = null,
          ),
          MinimalSelect<String>(
            label: 'Icon',
            value: iconKey.value,
            icon: iconForKey(iconKey.value),
            options: [
              for (final i in iconOptions)
                MinimalSelectOption(
                  i['key']!,
                  i['label']!,
                  icon: iconForKey(i['key']!),
                ),
            ],
            onChanged: (v) => iconKey.value = v,
          ),
          ColorSwatches(
            label: 'Colour',
            value: color.value,
            onChanged: (v) => color.value = v,
          ),
          if (initial != null)
            MinimalSwitch(
              value: hidden.value,
              onChanged: (v) => hidden.value = v,
              label: 'Hide from lists',
              showLabel: true,
            ),
          MinimalButton(
            initial == null ? 'Create category' : 'Save changes',
            expand: true,
            onPressed: save,
          ),
          if (edited)
            MinimalButton(
              'Put back as built in (${builtIn!.name})',
              variant: MinimalButtonVariant.secondary,
              expand: true,
              onPressed: () {
                onRemove(initial!.id);
                context.pop();
              },
            ),
          if (initial != null && builtIn == null)
            MinimalButton(
              'Delete category',
              variant: MinimalButtonVariant.secondary,
              expand: true,
              onPressed: delete,
            ),
        ],
      ),
    );
  }
}
