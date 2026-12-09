import 'dart:async';

import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/core/ui/ticket_card.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/presentation/add_product_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/edit_quantity_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/list_form_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _largeTextScaleThreshold = 1.5;

/// Detail screen for a single open shopping list, displaying its pending items,
/// quantity steppers, swipe-to-remove with undo, list rename, and product adder.
class ShoppingListDetailScreen extends ConsumerStatefulWidget {
  const ShoppingListDetailScreen({
    super.key,
    required this.listId,
    required this.repository,
    this.onRefresh,
  });

  static const skeletonKey = Key('shopping_list_detail_skeleton');
  static const renameButtonKey = Key('shopping_list_rename_button');

  static Key itemKey(String itemId) => Key('shopping_item_$itemId');

  static Key decrementButtonKey(String itemId) =>
      Key('shopping_item_decrement_$itemId');

  static Key incrementButtonKey(String itemId) =>
      Key('shopping_item_increment_$itemId');

  static Key quantityButtonKey(String itemId) =>
      Key('shopping_item_quantity_$itemId');

  final String listId;
  final ShoppingRepository repository;
  final Future<void> Function()? onRefresh;

  @override
  ConsumerState<ShoppingListDetailScreen> createState() =>
      _ShoppingListDetailScreenState();
}

class _ShoppingListDetailScreenState
    extends ConsumerState<ShoppingListDetailScreen> {
  static Future<void> _noopRefresh() async {}

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _updateQuantity(
    ShoppingListItem item,
    Decimal nextQuantity,
  ) async {
    try {
      await widget.repository.updateItemQuantity(
        itemId: item.id,
        quantity: normalizeItemQuantity(nextQuantity),
      );
    } on BusinessRuleException catch (exception) {
      _showErrorSnackBar(mapShoppingError(exception));
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'shopping list detail screen',
        ),
      );
      _showErrorSnackBar('Could not update quantity. Try again.');
    }
  }

  void _scheduleRemoveItem(ShoppingListItem item) {
    final messenger = ScaffoldMessenger.of(context);
    final removalsNotifier = ref.read(pendingItemRemovalsProvider.notifier);
    final repository = widget.repository;

    messenger.hideCurrentSnackBar();
    removalsNotifier.hide(item.id);

    var undone = false;
    final controller = messenger.showSnackBar(
      SnackBar(
        content: const Text('Product removed'),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            undone = true;
            removalsNotifier.restore(item.id);
          },
        ),
      ),
    );

    unawaited(
      controller.closed.then((reason) async {
        if (undone || reason == SnackBarClosedReason.action) {
          removalsNotifier.restore(item.id);
          return;
        }
        try {
          await repository.removeItem(itemId: item.id);
        } on BusinessRuleException catch (exception) {
          removalsNotifier.restore(item.id);
          if (mounted) {
            _showErrorSnackBar(mapShoppingError(exception));
          }
        } catch (error, stack) {
          removalsNotifier.restore(item.id);
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stack,
              library: 'shopping list detail screen',
            ),
          );
          if (mounted) {
            _showErrorSnackBar('Could not remove product. Try again.');
          }
        }
      }),
    );
  }

  Future<void> _openRenameSheet(ShoppingList list) {
    return showListFormSheet(
      context: context,
      repository: widget.repository,
      existingList: list,
    );
  }

  Future<void> _openAddProductSheet() {
    return showAddProductSheet(
      context: context,
      listId: widget.listId,
      repository: widget.repository,
    );
  }

  @override
  Widget build(BuildContext context) {
    final listArgs = (repository: widget.repository, listId: widget.listId);
    final listAsync = ref.watch(shoppingListProvider(listArgs));
    final itemsAsync = ref.watch(shoppingListItemsProvider(listArgs));
    final productsAsync = ref.watch(activeProductsProvider(widget.repository));
    final pendingRemovalIds = ref.watch(pendingItemRemovalsProvider);

    final isInitialLoading =
        (listAsync.isLoading && !listAsync.hasValue) ||
        (itemsAsync.isLoading && !itemsAsync.hasValue) ||
        (productsAsync.isLoading && !productsAsync.hasValue);
    final hasError =
        listAsync.hasError || itemsAsync.hasError || productsAsync.hasError;
    final list = listAsync.value;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(
          list?.name ?? 'Shopping',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (list != null && list.status == ShoppingListStatus.open)
            IconButton(
              key: ShoppingListDetailScreen.renameButtonKey,
              onPressed: () => _openRenameSheet(list),
              tooltip: 'Rename list',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: widget.onRefresh ?? _noopRefresh,
        child: _buildBody(
          context: context,
          list: list,
          items: itemsAsync.value ?? const <ShoppingListItem>[],
          products: productsAsync.value ?? const <Product>[],
          pendingRemovalIds: pendingRemovalIds,
          isInitialLoading: isInitialLoading,
          hasError: hasError,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ShoppingList? list,
    required List<ShoppingListItem> items,
    required List<Product> products,
    required Set<String> pendingRemovalIds,
    required bool isInitialLoading,
    required bool hasError,
  }) {
    if (isInitialLoading) {
      return const _DetailSkeleton(key: ShoppingListDetailScreen.skeletonKey);
    }

    if (hasError) {
      return const _DetailMessageState(
        message: 'Could not load this shopping list.',
      );
    }

    if (list == null) {
      return const _DetailMessageState(message: 'Shopping list not found.');
    }

    final productsById = {for (final product in products) product.id: product};
    final pendingItems = items
        .where(
          (item) =>
              item.status == ShoppingItemStatus.pending &&
              !pendingRemovalIds.contains(item.id),
        )
        .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          formatItemCount(pendingItems.length),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (pendingItems.isEmpty)
          const _EmptyListHint()
        else
          TicketCard(
            padding: const EdgeInsets.fromLTRB(
              0,
              4,
              0,
              4 + TicketEdgeClipper.toothDepth,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < pendingItems.length; i++) ...[
                  if (i > 0) const Divider(),
                  _ShoppingItemTile(
                    item: pendingItems[i],
                    product: productsById[pendingItems[i].productId],
                    onIncrement: () => _updateQuantity(
                      pendingItems[i],
                      pendingItems[i].quantity + Decimal.one,
                    ),
                    onDecrement: pendingItems[i].quantity > Decimal.one
                        ? () => _updateQuantity(
                            pendingItems[i],
                            pendingItems[i].quantity - Decimal.one,
                          )
                        : null,
                    onEditQuantity: () => showEditQuantitySheet(
                      context: context,
                      item: pendingItems[i],
                      productName:
                          productsById[pendingItems[i].productId]?.name ??
                          'Product',
                      unit:
                          productsById[pendingItems[i].productId]?.unit ??
                          ProductUnit.unit,
                      repository: widget.repository,
                    ),
                    onRemove: () => _scheduleRemoveItem(pendingItems[i]),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: list.status == ShoppingListStatus.open
              ? _openAddProductSheet
              : null,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
            ),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Add product'),
        ),
      ],
    );
  }
}

class _ShoppingItemTile extends StatelessWidget {
  const _ShoppingItemTile({
    required this.item,
    required this.product,
    required this.onIncrement,
    required this.onDecrement,
    required this.onEditQuantity,
    required this.onRemove,
  });

  final ShoppingListItem item;
  final Product? product;
  final VoidCallback onIncrement;
  final VoidCallback? onDecrement;
  final VoidCallback onEditQuantity;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final productName = product?.name ?? 'Product';
    final unit = product?.unit ?? ProductUnit.unit;
    final stackControls =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(productName, style: theme.textTheme.titleMedium),
        const SizedBox(height: 2),
        Text(
          unit.wireValue,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );

    final stepper = _QuantityStepper(
      itemId: item.id,
      quantity: item.quantity,
      onIncrement: onIncrement,
      onDecrement: onDecrement,
      onTapQuantity: onEditQuantity,
    );

    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: 'Remove'): onRemove,
      },
      child: Dismissible(
        key: ShoppingListDetailScreen.itemKey(item.id),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => onRemove(),
        background: Container(
          color: colors.surfaceHigh,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.delete_outline, color: colors.negative, size: 20),
              const SizedBox(width: 6),
              Text(
                'Remove',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.negative,
                ),
              ),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: stackControls
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [info, const SizedBox(height: 10), stepper],
                )
              : Row(
                  children: [
                    Expanded(child: info),
                    const SizedBox(width: 12),
                    stepper,
                  ],
                ),
        ),
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.itemId,
    required this.quantity,
    required this.onIncrement,
    required this.onDecrement,
    required this.onTapQuantity,
  });

  final String itemId;
  final Decimal quantity;
  final VoidCallback onIncrement;
  final VoidCallback? onDecrement;
  final VoidCallback onTapQuantity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
        border: Border.all(color: colors.outlineDivider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ShoppingListDetailScreen.decrementButtonKey(itemId),
            onPressed: onDecrement,
            tooltip: 'Decrease quantity',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.remove, size: 18),
          ),
          Semantics(
            button: true,
            label: 'Quantity',
            child: InkWell(
              key: ShoppingListDetailScreen.quantityButtonKey(itemId),
              onTap: onTapQuantity,
              borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Center(
                    child: Text(
                      formatItemQuantity(quantity),
                      style: AhorraTheme.money(
                        theme.textTheme.bodyLarge,
                      )?.copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: ShoppingListDetailScreen.incrementButtonKey(itemId),
            onPressed: onIncrement,
            tooltip: 'Increase quantity',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.add, size: 18),
          ),
        ],
      ),
    );
  }
}

class _EmptyListHint extends StatelessWidget {
  const _EmptyListHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      child: Text(
        'No products on this list yet.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _DetailMessageState extends StatelessWidget {
  const _DetailMessageState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: const [
        SkeletonBox(width: 96, height: 20),
        SizedBox(height: 12),
        SkeletonBox(height: 220),
        SizedBox(height: 16),
        SkeletonBox(height: 48),
      ],
    );
  }
}
