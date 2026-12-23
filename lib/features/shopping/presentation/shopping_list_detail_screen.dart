import 'dart:async';

import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/core/ui/stale_rate_banner.dart';
import 'package:ahorra_app/core/ui/ticket_card.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_expense_gateway.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/add_product_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/close_list_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/edit_quantity_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/edit_product_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/list_form_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/sell_usdt_card.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_item_row.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_summary_bar.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Detail screen for a single open shopping list, supporting list editing,
/// buy mode with inline price confirmation, bought-item correction/unbuy, and
/// live USD/Bs/USDT totals read from Drift.
class ShoppingListDetailScreen extends ConsumerStatefulWidget {
  const ShoppingListDetailScreen({
    super.key,
    required this.listId,
    required this.repository,
    this.expenseGateway,
    this.rates = const ShoppingRatesSnapshot(
      ageText: 'No data',
      isStale: false,
    ),
    this.todayCaracas,
    this.onOpenList,
    this.onOpenRates,
    this.onRefresh,
  });

  static const skeletonKey = Key('shopping_list_detail_skeleton');
  static const renameButtonKey = Key('shopping_list_rename_button');
  static const goToStoreButtonKey = Key('shopping_go_to_store_button');
  static const finishShoppingButtonKey = Key('shopping_finish_button');
  static const newPurchaseButtonKey = Key('shopping_new_purchase_button');
  static const summaryBarKey = Key('shopping_summary_bar');
  static const sellUsdtCardKey = Key('shopping_sell_usdt_card');
  static const closedBannerKey = Key('shopping_closed_banner');
  static const templateBannerKey = Key('shopping_template_banner');

  static Key itemKey(String itemId) => ShoppingItemRowKeys.item(itemId);
  static Key decrementButtonKey(String itemId) =>
      ShoppingItemRowKeys.decrementButton(itemId);
  static Key incrementButtonKey(String itemId) =>
      ShoppingItemRowKeys.incrementButton(itemId);
  static Key quantityButtonKey(String itemId) =>
      ShoppingItemRowKeys.quantityButton(itemId);
  static Key buyCheckboxKey(String itemId) =>
      ShoppingItemRowKeys.buyCheckbox(itemId);
  static Key priceFieldKey(String itemId) =>
      ShoppingItemRowKeys.priceField(itemId);
  static Key currencyOptionKey(String itemId, ShoppingCurrency currency) =>
      ShoppingItemRowKeys.currencyOption(itemId, currency);
  static Key confirmPriceButtonKey(String itemId) =>
      ShoppingItemRowKeys.confirmPriceButton(itemId);
  static Key cancelPriceButtonKey(String itemId) =>
      ShoppingItemRowKeys.cancelPriceButton(itemId);
  static Key oldPriceStrikeKey(String itemId) =>
      ShoppingItemRowKeys.oldPriceStrike(itemId);
  static Key correctBoughtPriceButtonKey(String itemId) =>
      ShoppingItemRowKeys.correctBoughtPriceButton(itemId);

  final String listId;
  final ShoppingRepository repository;
  final ShoppingExpenseGateway? expenseGateway;
  final ShoppingRatesSnapshot rates;
  final DateTime? todayCaracas;
  final ValueChanged<ShoppingList>? onOpenList;
  final VoidCallback? onOpenRates;
  final Future<void> Function()? onRefresh;

  @override
  ConsumerState<ShoppingListDetailScreen> createState() =>
      _ShoppingListDetailScreenState();
}

class _ShoppingListDetailScreenState
    extends ConsumerState<ShoppingListDetailScreen> {
  static Future<void> _noopRefresh() async {}
  static void _noopOpenRates() {}

  bool _isBuyMode = false;
  bool _isStartingPurchase = false;
  String? _editingItemId;
  String? _savingItemId;
  final Map<String, ShoppingPriceRef> _previousPricesByItemId = {};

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

  void _startBuyOrCorrect(ShoppingListItem item) {
    if (!widget.rates.hasUsableRates) {
      _showErrorSnackBar(
        mapShoppingError(const ShoppingRatesUnavailableException()),
      );
      return;
    }
    setState(() {
      _editingItemId = _editingItemId == item.id ? null : item.id;
    });
  }

  Future<String?> _confirmBuyPrice(
    ShoppingListItem item,
    Product? product,
    Decimal price,
    ShoppingCurrency currency,
  ) async {
    if (!widget.rates.hasUsableRates) {
      return mapShoppingError(const ShoppingRatesUnavailableException());
    }

    final ShoppingPriceRef? prior =
        item.status == ShoppingItemStatus.bought &&
            item.boughtPrice != null &&
            item.boughtCurrency != null
        ? (price: item.boughtPrice!, currency: item.boughtCurrency!)
        : (product?.lastPrice != null && product?.lastPriceCurrency != null
              ? (
                  price: product!.lastPrice!,
                  currency: product.lastPriceCurrency!,
                )
              : null);

    setState(() => _savingItemId = item.id);
    try {
      await widget.repository.buyItem(
        itemId: item.id,
        price: price,
        currency: currency,
      );
      if (!mounted) return null;
      setState(() {
        if (prior != null) {
          _previousPricesByItemId[item.id] = prior;
        }
        _editingItemId = null;
        _savingItemId = null;
      });
      return null;
    } on BusinessRuleException catch (exception) {
      if (mounted) setState(() => _savingItemId = null);
      return mapShoppingError(exception);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'shopping list detail screen',
        ),
      );
      if (mounted) setState(() => _savingItemId = null);
      return 'Could not save purchase. Try again.';
    }
  }

  Future<void> _unbuyItem(ShoppingListItem item) async {
    setState(() => _savingItemId = item.id);
    try {
      await widget.repository.unbuyItem(itemId: item.id);
      if (!mounted) return;
      setState(() {
        if (_editingItemId == item.id) _editingItemId = null;
        _previousPricesByItemId.remove(item.id);
        _savingItemId = null;
      });
    } on BusinessRuleException catch (exception) {
      if (mounted) setState(() => _savingItemId = null);
      _showErrorSnackBar(mapShoppingError(exception));
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'shopping list detail screen',
        ),
      );
      if (mounted) setState(() => _savingItemId = null);
      _showErrorSnackBar('Could not revert item. Try again.');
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

  Future<void> _openCloseListSheet(
    ShoppingList list,
    List<ShoppingListItem> items,
  ) async {
    final gateway = widget.expenseGateway;
    if (gateway == null) return;
    final closed = await showCloseListSheet(
      context: context,
      list: list,
      items: items,
      repository: widget.repository,
      expenseGateway: gateway,
      rates: widget.rates,
      todayCaracas: widget.todayCaracas ?? caracasShoppingDate(DateTime.now()),
    );
    if (closed != null && mounted) {
      setState(() {
        _isBuyMode = false;
        _editingItemId = null;
      });
    }
  }

  Future<void> _startPurchaseFromTemplate(ShoppingList template) async {
    if (_isStartingPurchase) return;
    setState(() => _isStartingPurchase = true);
    try {
      final created = await widget.repository.startPurchaseFromTemplate(
        templateId: template.id,
      );
      if (!mounted) return;
      setState(() => _isStartingPurchase = false);
      widget.onOpenList?.call(created);
    } on BusinessRuleException catch (exception) {
      if (mounted) setState(() => _isStartingPurchase = false);
      _showErrorSnackBar(mapShoppingError(exception));
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'shopping list detail screen',
        ),
      );
      if (mounted) setState(() => _isStartingPurchase = false);
      _showErrorSnackBar('Could not start purchase. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final listArgs = (repository: widget.repository, listId: widget.listId);
    final listAsync = ref.watch(shoppingListProvider(listArgs));
    final itemsAsync = ref.watch(shoppingListItemsProvider(listArgs));
    final productsAsync = ref.watch(activeProductsProvider(widget.repository));
    final totalsAsync = ref.watch(
      shoppingListTotalsProvider(
        ShoppingListTotalsArgs(
          repository: widget.repository,
          listId: widget.listId,
          rates: widget.rates,
        ),
      ),
    );
    final pendingRemovalIds = ref.watch(pendingItemRemovalsProvider);

    final isInitialLoading =
        (listAsync.isLoading && !listAsync.hasValue) ||
        (itemsAsync.isLoading && !itemsAsync.hasValue) ||
        (productsAsync.isLoading && !productsAsync.hasValue) ||
        (totalsAsync.isLoading && !totalsAsync.hasValue);
    final hasError =
        listAsync.hasError ||
        itemsAsync.hasError ||
        productsAsync.hasError ||
        totalsAsync.hasError;
    final list = listAsync.value;
    final products = productsAsync.value ?? const <Product>[];
    final productsById = {for (final product in products) product.id: product};
    final visibleItems = (itemsAsync.value ?? const <ShoppingListItem>[])
        .where((item) => !pendingRemovalIds.contains(item.id))
        .toList();
    final boughtItems = visibleItems
        .where((item) => item.status == ShoppingItemStatus.bought)
        .toList();
    final effectiveBcv = widget.rates.hasUsableRates
        ? widget.rates.bcvValue
        : null;
    final effectiveUsdt = widget.rates.hasUsableRates
        ? widget.rates.usdtValue
        : null;
    final totals =
        totalsAsync.value ??
        computeShoppingListTotals(
          items: const [],
          productsById: const {},
          bcvRate: effectiveBcv,
          usdtRate: effectiveUsdt,
          purchaseRatesByItemId: const {},
        );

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
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: widget.onRefresh ?? _noopRefresh,
              child: _buildBody(
                context: context,
                list: list,
                visibleItems: visibleItems,
                productsById: productsById,
                totals: totals,
                isInitialLoading: isInitialLoading,
                hasError: hasError,
              ),
            ),
          ),
          if (!isInitialLoading &&
              !hasError &&
              list != null &&
              list.status == ShoppingListStatus.open &&
              !list.isTemplate)
            ShoppingSummaryBar(
              key: ShoppingListDetailScreen.summaryBarKey,
              totals: totals,
              rates: widget.rates,
              isBuyMode: _isBuyMode,
              boughtCount: boughtItems.length,
              totalCount: visibleItems.length,
              goToStoreButtonKey: ShoppingListDetailScreen.goToStoreButtonKey,
              finishShoppingButtonKey:
                  ShoppingListDetailScreen.finishShoppingButtonKey,
              onGoToStore: () => setState(() => _isBuyMode = true),
              onFinishShopping: () => _openCloseListSheet(list, visibleItems),
            ),
          if (!isInitialLoading && !hasError && list != null && list.isTemplate)
            _TemplateActionBar(
              buttonKey: ShoppingListDetailScreen.newPurchaseButtonKey,
              isStarting: _isStartingPurchase,
              onNewPurchase: () => _startPurchaseFromTemplate(list),
            ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ShoppingList? list,
    required List<ShoppingListItem> visibleItems,
    required Map<String, Product> productsById,
    required ShoppingListTotals totals,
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

    final isTemplate = list.isTemplate;
    final isClosed = !isTemplate && list.status == ShoppingListStatus.closed;
    final effectiveBuyMode = !isTemplate && !isClosed && _isBuyMode;
    final pendingItems = visibleItems
        .where((item) => item.status == ShoppingItemStatus.pending)
        .toList();
    final boughtItems = visibleItems
        .where((item) => item.status == ShoppingItemStatus.bought)
        .toList();

    final showStaleBanner = widget.rates.showsRateWarning;
    final todayCaracas =
        widget.todayCaracas ?? caracasShoppingDate(DateTime.now());
    final rateDateNote = widget.rates.olderRateDateNote(todayCaracas);
    final headerCountText =
        (!isTemplate && (isClosed || effectiveBuyMode || boughtItems.isNotEmpty))
        ? '${boughtItems.length} of ${visibleItems.length} bought'
        : formatItemCount(pendingItems.length);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: RateChip(
            bcvText: widget.rates.bcvValue == null
                ? '—'
                : formatVeDecimal(widget.rates.bcvValue!),
            usdtText: widget.rates.usdtValue == null
                ? '—'
                : formatVeDecimal(widget.rates.usdtValue!),
            ageText: widget.rates.ageText,
            isStale: widget.rates.isStale || widget.rates.hasMissingRate,
            onTap: widget.onOpenRates ?? _noopOpenRates,
          ),
        ),
        if (isTemplate) ...[
          const SizedBox(height: 12),
          const _TemplateBanner(
            key: ShoppingListDetailScreen.templateBannerKey,
          ),
        ],
        if (isClosed) ...[
          const SizedBox(height: 12),
          _ClosedListBanner(
            key: ShoppingListDetailScreen.closedBannerKey,
            list: list,
            boughtItems: boughtItems,
            bcvRate: widget.rates.bcvValue,
          ),
        ],
        if (showStaleBanner) ...[
          const SizedBox(height: 12),
          if (widget.rates.isOfflineFallback)
            const StaleRateBanner.offline()
          else
            StaleRateBanner.outdated(ageText: widget.rates.ageText),
        ],
        const SizedBox(height: 12),
        Text(
          headerCountText,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        if (visibleItems.isEmpty)
          const _EmptyListHint()
        else if (pendingItems.isNotEmpty)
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
                  PendingShoppingItemRow(
                    item: pendingItems[i],
                    product: productsById[pendingItems[i].productId],
                    isBuyMode: effectiveBuyMode,
                    readOnly: isClosed,
                    isConfirmingPrice:
                        effectiveBuyMode &&
                        _editingItemId == pendingItems[i].id,
                    isSavingPrice:
                        effectiveBuyMode && _savingItemId == pendingItems[i].id,
                    rateDateNote: rateDateNote,
                    onToggleBuy: () => _startBuyOrCorrect(pendingItems[i]),
                    onConfirmPrice: (price, currency) => _confirmBuyPrice(
                      pendingItems[i],
                      productsById[pendingItems[i].productId],
                      price,
                      currency,
                    ),
                    onCancelPrice: () => setState(() => _editingItemId = null),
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
                    onEditProduct:
                        isClosed ||
                            productsById[pendingItems[i].productId] == null
                        ? null
                        : () => showEditProductSheet(
                            context: context,
                            product: productsById[pendingItems[i].productId]!,
                            repository: widget.repository,
                          ),
                  ),
                ],
              ],
            ),
          ),
        if (!isClosed) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _openAddProductSheet,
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
        if (boughtItems.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Bought', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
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
                for (var i = 0; i < boughtItems.length; i++) ...[
                  if (i > 0) const Divider(),
                  BoughtShoppingItemRow(
                    item: boughtItems[i],
                    product: productsById[boughtItems[i].productId],
                    previousPrice: _previousPricesByItemId[boughtItems[i].id],
                    readOnly: isClosed,
                    isConfirmingPrice:
                        !isClosed && _editingItemId == boughtItems[i].id,
                    isSavingPrice:
                        !isClosed && _savingItemId == boughtItems[i].id,
                    rateDateNote: rateDateNote,
                    onUnbuy: () => _unbuyItem(boughtItems[i]),
                    onStartCorrect: () => _startBuyOrCorrect(boughtItems[i]),
                    onConfirmPrice: (price, currency) => _confirmBuyPrice(
                      boughtItems[i],
                      productsById[boughtItems[i].productId],
                      price,
                      currency,
                    ),
                    onCancelPrice: () => setState(() => _editingItemId = null),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        SellUsdtCard(
          key: ShoppingListDetailScreen.sellUsdtCardKey,
          totals: totals,
          rates: widget.rates,
          isBuyMode: isClosed || effectiveBuyMode,
          boughtCount: boughtItems.length,
          todayCaracas: todayCaracas,
          onOpenRates: widget.onOpenRates,
        ),
      ],
    );
  }
}

class _TemplateBanner extends StatelessWidget {
  const _TemplateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        border: Border.all(color: colors.outlineDivider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.bookmark_outline,
              size: 20,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Store template · Start a new purchase to shop from a copy.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateActionBar extends StatelessWidget {
  const _TemplateActionBar({
    required this.buttonKey,
    required this.isStarting,
    required this.onNewPurchase,
  });

  final Key buttonKey;
  final bool isStarting;
  final VoidCallback onNewPurchase;

  @override
  Widget build(BuildContext context) {
    final colors = context.ahorraColors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        border: Border(top: BorderSide(color: colors.outlineDivider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: buttonKey,
              onPressed: isStarting ? null : onNewPurchase,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
                ),
              ),
              icon: const Icon(Icons.shopping_cart_outlined),
              label: const Text('New purchase'),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClosedListBanner extends StatelessWidget {
  const _ClosedListBanner({
    super.key,
    required this.list,
    required this.boughtItems,
    required this.bcvRate,
  });

  final ShoppingList list;
  final List<ShoppingListItem> boughtItems;
  final Decimal? bcvRate;

  ShoppingCloseExpense? _resolveExpenseAmount() {
    try {
      return computeShoppingCloseExpense(
        items: boughtItems,
        productsById: const {},
        bcvRate: bcvRate,
      );
    } on BusinessRuleException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final closedDate = caracasShoppingDate(list.closedAt ?? list.updatedAt);
    final dateText = DateFormat('d MMM yyyy', 'en_US').format(closedDate);
    final closeExpense = _resolveExpenseAmount();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.positive.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        border: Border.all(color: colors.positive.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.check_circle_outline,
              size: 20,
              color: colors.positive,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Closed on $dateText',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.positive,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (closeExpense != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Expense recorded: ${formatShoppingMoney(closeExpense.amount, closeExpense.currency)}',
                    style: AhorraTheme.money(
                      theme.textTheme.bodyMedium,
                    )?.copyWith(color: theme.colorScheme.onSurface),
                  ),
                ],
              ],
            ),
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
