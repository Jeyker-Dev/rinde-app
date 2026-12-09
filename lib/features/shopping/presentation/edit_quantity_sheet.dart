import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_sheet_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the modal bottom sheet to enter an exact decimal quantity for [item].
Future<bool?> showEditQuantitySheet({
  required BuildContext context,
  required ShoppingListItem item,
  required String productName,
  required ProductUnit unit,
  required ShoppingRepository repository,
}) {
  return showShoppingModalSheet<bool>(
    context: context,
    builder: (sheetContext) => EditQuantitySheet(
      item: item,
      productName: productName,
      unit: unit,
      repository: repository,
      onSaved: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
}

/// Modal bottom sheet form to update a pending item's quantity to 3 decimals.
class EditQuantitySheet extends ConsumerStatefulWidget {
  const EditQuantitySheet({
    super.key,
    required this.item,
    required this.productName,
    required this.unit,
    required this.repository,
    this.onSaved,
    this.onCancel,
  });

  static const quantityFieldKey = Key('edit_quantity_field');

  final ShoppingListItem item;
  final String productName;
  final ProductUnit unit;
  final ShoppingRepository repository;
  final VoidCallback? onSaved;
  final VoidCallback? onCancel;

  @override
  ConsumerState<EditQuantitySheet> createState() => _EditQuantitySheetState();
}

class _EditQuantitySheetState extends ConsumerState<EditQuantitySheet> {
  late final TextEditingController _quantityController;
  late final EditQuantityInitArgs _args = (
    itemId: widget.item.id,
    initialText: formatItemQuantity(widget.item.quantity),
  );

  @override
  void initState() {
    super.initState();
    _quantityController = TextEditingController(text: _args.initialText);
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final saved = await ref
        .read(editQuantityControllerProvider(_args).notifier)
        .submit(widget.repository);
    if (!saved || !mounted) return;
    if (widget.onSaved != null) {
      widget.onSaved!();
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
    final state = ref.watch(editQuantityControllerProvider(_args));
    final controller = ref.read(editQuantityControllerProvider(_args).notifier);
    final theme = Theme.of(context);

    return ShoppingSheetLayout(
      primaryLabel: 'Save',
      isSaving: state.isSaving,
      submitError: state.submitError,
      onPrimary: _save,
      onCancel: _cancel,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Quantity', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            '${widget.productName} (${widget.unit.wireValue})',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: EditQuantitySheet.quantityFieldKey,
            controller: _quantityController,
            enabled: !state.isSaving,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            style: AhorraTheme.money(theme.textTheme.headlineMedium),
            onChanged: controller.setQuantityText,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: '1,000',
              suffixText: widget.unit.wireValue,
              errorText: state.quantityError,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
    );
  }
}
