import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_sheet_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the modal bottom sheet to create a list or rename [existingList].
Future<ShoppingList?> showListFormSheet({
  required BuildContext context,
  required ShoppingRepository repository,
  ShoppingList? existingList,
}) {
  return showShoppingModalSheet<ShoppingList>(
    context: context,
    builder: (sheetContext) => ListFormSheet(
      repository: repository,
      existingList: existingList,
      onSaved: (list) => Navigator.of(sheetContext).pop(list),
      onCancel: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// Modal bottom sheet form to create or rename an open shopping list.
class ListFormSheet extends ConsumerStatefulWidget {
  const ListFormSheet({
    super.key,
    required this.repository,
    this.existingList,
    this.onSaved,
    this.onCancel,
  });

  static const nameFieldKey = Key('list_form_name_field');
  static const shoppingListTypeKey = Key('list_form_type_shopping_list');
  static const storeTemplateTypeKey = Key('list_form_type_store_template');

  final ShoppingRepository repository;
  final ShoppingList? existingList;
  final ValueChanged<ShoppingList>? onSaved;
  final VoidCallback? onCancel;

  @override
  ConsumerState<ListFormSheet> createState() => _ListFormSheetState();
}

class _ListFormSheetState extends ConsumerState<ListFormSheet> {
  late final TextEditingController _nameController;
  late final ListFormInitArgs _args = (
    listId: widget.existingList?.id,
    initialName: widget.existingList?.name ?? '',
  );

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _args.initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final saved = await ref
        .read(listFormControllerProvider(_args).notifier)
        .submit(widget.repository);
    if (saved == null || !mounted) return;
    if (widget.onSaved != null) {
      widget.onSaved!(saved);
      return;
    }
    Navigator.of(context).maybePop(saved);
  }

  void _cancel() {
    if (widget.onCancel != null) {
      widget.onCancel!();
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(listFormControllerProvider(_args));
    final controller = ref.read(listFormControllerProvider(_args).notifier);
    final theme = Theme.of(context);
    final isCreate = widget.existingList == null;
    final title = isCreate ? 'Create list' : 'Rename list';

    return ShoppingSheetLayout(
      primaryLabel: 'Save',
      isSaving: state.isSaving,
      submitError: state.submitError,
      onPrimary: _save,
      onCancel: _cancel,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          if (isCreate) ...[
            const SizedBox(height: 16),
            Text('Type', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: ListFormSheet.shoppingListTypeKey,
                  label: const Text('Shopping list'),
                  selected: !state.isTemplate,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: state.isSaving
                      ? null
                      : (_) => controller.setIsTemplate(false),
                ),
                ChoiceChip(
                  key: ListFormSheet.storeTemplateTypeKey,
                  label: const Text('Store template'),
                  selected: state.isTemplate,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: state.isSaving
                      ? null
                      : (_) => controller.setIsTemplate(true),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text('List name', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            key: ListFormSheet.nameFieldKey,
            controller: _nameController,
            enabled: !state.isSaving,
            autofocus: true,
            maxLines: 1,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: controller.setNameText,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: state.isTemplate
                  ? 'e.g. Butcher'
                  : 'e.g. Weekly groceries',
              errorText: state.nameError,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
    );
  }
}
