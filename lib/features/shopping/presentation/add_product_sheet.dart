import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_sheet_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the modal bottom sheet to search, create, and add a product to [listId].
Future<bool?> showAddProductSheet({
  required BuildContext context,
  required String listId,
  required ShoppingRepository repository,
}) {
  return showShoppingModalSheet<bool>(
    context: context,
    builder: (sheetContext) => AddProductSheet(
      listId: listId,
      repository: repository,
      onAdded: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
}

/// Modal bottom sheet with case-insensitive catalog autocomplete and inline
/// product creation (name and unit only).
class AddProductSheet extends ConsumerStatefulWidget {
  const AddProductSheet({
    super.key,
    required this.listId,
    required this.repository,
    this.onAdded,
    this.onCancel,
  });

  static const nameFieldKey = Key('add_product_name_field');

  static Key unitOptionKey(ProductUnit unit) =>
      Key('add_product_unit_${unit.wireValue}');

  static Key matchOptionKey(String productId) =>
      Key('add_product_match_$productId');

  final String listId;
  final ShoppingRepository repository;
  final VoidCallback? onAdded;
  final VoidCallback? onCancel;

  @override
  ConsumerState<AddProductSheet> createState() => _AddProductSheetState();
}

class _AddProductSheetState extends ConsumerState<AddProductSheet> {
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _selectMatch(Product product) async {
    final added = await ref
        .read(addProductControllerProvider(widget.listId).notifier)
        .addExistingProduct(repository: widget.repository, product: product);
    if (added && mounted) {
      _closeAdded();
    }
  }

  Future<void> _createProduct() async {
    final added = await ref
        .read(addProductControllerProvider(widget.listId).notifier)
        .createAndAddProduct(repository: widget.repository);
    if (added && mounted) {
      _closeAdded();
    }
  }

  void _closeAdded() {
    if (widget.onAdded != null) {
      widget.onAdded!();
      return;
    }
    Navigator.of(context).maybePop(true);
  }

  void _cancel() {
    if (widget.onCancel != null) {
      widget.onCancel!();
      return;
    }
    Navigator.of(context).maybePop(false);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addProductControllerProvider(widget.listId));
    final controller = ref.read(
      addProductControllerProvider(widget.listId).notifier,
    );
    final productsAsync = ref.watch(activeProductsProvider(widget.repository));
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return ShoppingSheetLayout(
      primaryLabel: 'Create',
      isSaving: state.isSaving,
      submitError: state.submitError,
      onPrimary: _createProduct,
      onCancel: _cancel,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add product', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          Text(
            'Product name (type to search)',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            key: AddProductSheet.nameFieldKey,
            controller: _nameController,
            enabled: !state.isSaving,
            autofocus: true,
            maxLines: 1,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: controller.setNameText,
            decoration: InputDecoration(
              hintText: 'e.g. Rice',
              errorText: state.nameError,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          _MatchesSection(
            productsAsync: productsAsync,
            query: state.nameText,
            enabled: !state.isSaving,
            onSelect: _selectMatch,
          ),
          const SizedBox(height: 16),
          Text('Unit (unit / kg / l)', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _UnitSelector(
            selected: state.unit,
            enabled: !state.isSaving,
            surfaceColor: colors.surfaceCard,
            dividerColor: colors.outlineDivider,
            onSelect: controller.setUnit,
          ),
        ],
      ),
    );
  }
}

class _MatchesSection extends StatelessWidget {
  const _MatchesSection({
    required this.productsAsync,
    required this.query,
    required this.enabled,
    required this.onSelect,
  });

  final AsyncValue<List<Product>> productsAsync;
  final String query;
  final bool enabled;
  final ValueChanged<Product> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    if (productsAsync.isLoading && !productsAsync.hasValue) {
      return const SkeletonBox(height: 48);
    }

    if (productsAsync.hasError) {
      return Text(
        'Could not load products.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    final products = productsAsync.value ?? const <Product>[];
    final normalizedQuery = query.trim().toLowerCase();
    final matches = normalizedQuery.isEmpty
        ? products
        : products
              .where((p) => p.name.toLowerCase().contains(normalizedQuery))
              .toList();

    if (matches.isEmpty) {
      if (normalizedQuery.isEmpty) {
        return const SizedBox.shrink();
      }
      return Text(
        'No matching products. Choose a unit below to create it.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < matches.length; i++) ...[
            if (i > 0) const Divider(),
            InkWell(
              key: AddProductSheet.matchOptionKey(matches[i].id),
              onTap: enabled ? () => onSelect(matches[i]) : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          matches[i].name,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        matches[i].unit.wireValue,
                        style: theme.textTheme.labelMedium,
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.add,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnitSelector extends StatelessWidget {
  const _UnitSelector({
    required this.selected,
    required this.enabled,
    required this.surfaceColor,
    required this.dividerColor,
    required this.onSelect,
  });

  final ProductUnit selected;
  final bool enabled;
  final Color surfaceColor;
  final Color dividerColor;
  final ValueChanged<ProductUnit> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
        border: Border.all(color: dividerColor),
      ),
      child: Row(
        children: [
          for (final unit in ProductUnit.values)
            Expanded(
              child: _UnitSegment(
                key: AddProductSheet.unitOptionKey(unit),
                label: unit.wireValue,
                selected: selected == unit,
                onTap: enabled ? () => onSelect(unit) : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _UnitSegment extends StatelessWidget {
  const _UnitSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? theme.colorScheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
