import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_sheet_chrome.dart';
import 'package:flutter/material.dart';

/// Opens the modal bottom sheet to rename [product] and change its unit.
Future<bool?> showEditProductSheet({
  required BuildContext context,
  required Product product,
  required ShoppingRepository repository,
}) {
  return showShoppingModalSheet<bool>(
    context: context,
    builder: (sheetContext) => EditProductSheet(
      product: product,
      repository: repository,
      onSaved: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
}

/// Modal bottom sheet form to edit a catalog product's name and unit.
class EditProductSheet extends StatefulWidget {
  const EditProductSheet({
    super.key,
    required this.product,
    required this.repository,
    this.onSaved,
    this.onCancel,
  });

  static const nameFieldKey = Key('edit_product_name_field');

  final Product product;
  final ShoppingRepository repository;
  final VoidCallback? onSaved;
  final VoidCallback? onCancel;

  @override
  State<EditProductSheet> createState() => _EditProductSheetState();
}

class _EditProductSheetState extends State<EditProductSheet> {
  late final TextEditingController _nameController;
  late ProductUnit _unit;
  bool _isSaving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.product.name);
    _unit = widget.product.unit;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _submitError = null;
    });
    try {
      await widget.repository.updateProduct(
        productId: widget.product.id,
        name: _nameController.text,
        unit: _unit,
      );
      if (!mounted) return;
      _finish(saved: true);
    } on BusinessRuleException catch (exception) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _submitError = mapShoppingError(exception);
      });
    }
  }

  void _finish({required bool saved}) {
    final callback = saved ? widget.onSaved : widget.onCancel;
    if (callback != null) {
      callback();
      return;
    }
    Navigator.of(context).maybePop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ShoppingSheetLayout(
      primaryLabel: 'Save',
      isSaving: _isSaving,
      submitError: _submitError,
      onPrimary: _save,
      onCancel: () => _finish(saved: false),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Edit product', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            key: EditProductSheet.nameFieldKey,
            controller: _nameController,
            enabled: !_isSaving,
            autofocus: true,
            textInputAction: TextInputAction.done,
            style: theme.textTheme.titleMedium,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 16),
          SegmentedButton<ProductUnit>(
            segments: [
              for (final unit in ProductUnit.values)
                ButtonSegment<ProductUnit>(
                  value: unit,
                  label: Text(unit.wireValue),
                ),
            ],
            selected: {_unit},
            onSelectionChanged: _isSaving
                ? null
                : (selection) => setState(() => _unit = selection.single),
          ),
        ],
      ),
    );
  }
}
