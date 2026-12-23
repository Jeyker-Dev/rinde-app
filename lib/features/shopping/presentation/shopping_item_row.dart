import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/core/ui/price_tag.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

const _largeTextScaleThreshold = 1.5;

/// Snapshot of a unit price before a correction or purchase in the current view.
typedef ShoppingPriceRef = ({Decimal price, ShoppingCurrency currency});

/// Row keys used by [ShoppingListDetailScreen] and its widget tests.
abstract final class ShoppingItemRowKeys {
  static Key item(String itemId) => Key('shopping_item_$itemId');
  static Key decrementButton(String itemId) =>
      Key('shopping_item_decrement_$itemId');
  static Key incrementButton(String itemId) =>
      Key('shopping_item_increment_$itemId');
  static Key quantityButton(String itemId) =>
      Key('shopping_item_quantity_$itemId');
  static Key buyCheckbox(String itemId) =>
      Key('shopping_item_checkbox_$itemId');
  static Key priceField(String itemId) => Key('shopping_buy_price_$itemId');
  static Key currencyOption(String itemId, ShoppingCurrency currency) =>
      Key('shopping_buy_currency_${itemId}_${currency.wireValue}');
  static Key confirmPriceButton(String itemId) =>
      Key('shopping_buy_confirm_$itemId');
  static Key cancelPriceButton(String itemId) =>
      Key('shopping_buy_cancel_$itemId');
  static Key oldPriceStrike(String itemId) => Key('shopping_old_price_$itemId');
  static Key correctBoughtPriceButton(String itemId) =>
      Key('shopping_correct_price_$itemId');
}

/// Pending item row with optional buy-mode checkbox, price tag, stepper,
/// swipe-to-remove, and inline unit-price confirmation.
class PendingShoppingItemRow extends StatelessWidget {
  const PendingShoppingItemRow({
    super.key,
    required this.item,
    required this.product,
    required this.isBuyMode,
    required this.isConfirmingPrice,
    required this.isSavingPrice,
    required this.onToggleBuy,
    required this.onConfirmPrice,
    required this.onCancelPrice,
    required this.onIncrement,
    required this.onDecrement,
    required this.onEditQuantity,
    required this.onRemove,
    this.onEditProduct,
    this.rateDateNote,
    this.readOnly = false,
  });

  final ShoppingListItem item;
  final Product? product;
  final bool isBuyMode;
  final bool isConfirmingPrice;
  final bool isSavingPrice;
  final VoidCallback onToggleBuy;
  final Future<String?> Function(Decimal price, ShoppingCurrency currency)
  onConfirmPrice;
  final VoidCallback onCancelPrice;
  final VoidCallback onIncrement;
  final VoidCallback? onDecrement;
  final VoidCallback onEditQuantity;
  final VoidCallback onRemove;
  final VoidCallback? onEditProduct;
  final String? rateDateNote;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final productName = product?.name ?? 'Product';
    final unit = product?.unit ?? ProductUnit.unit;
    final lastPrice = product?.lastPrice;
    final lastCurrency = product?.lastPriceCurrency;
    final stackControls =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ProductNameTarget(
          productName: productName,
          style: theme.textTheme.titleMedium,
          onTap: onEditProduct,
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              unit.wireValue,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (lastPrice != null && lastCurrency != null)
              PriceTag(
                text: '${formatShoppingMoney(lastPrice, lastCurrency)} / unit',
              ),
          ],
        ),
        if (lastPrice != null && lastCurrency != null) ...[
          const SizedBox(height: 4),
          Text(
            formatShoppingMoney(
              roundHalfEven(
                lastPrice * item.quantity,
                scale: shoppingPriceScale,
              ),
              lastCurrency,
            ),
            style: AhorraTheme.money(
              theme.textTheme.bodyMedium,
            )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );

    final Widget trailingQuantity = readOnly
        ? Text(
            '× ${formatItemQuantity(item.quantity)} ${unit.wireValue}',
            style: AhorraTheme.money(
              theme.textTheme.bodyMedium,
            )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          )
        : _QuantityStepper(
            itemId: item.id,
            quantity: item.quantity,
            onIncrement: onIncrement,
            onDecrement: onDecrement,
            onTapQuantity: onEditQuantity,
          );

    final rowContent = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: stackControls
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!readOnly && isBuyMode)
                          _BuyCheckTarget(
                            key: ShoppingItemRowKeys.buyCheckbox(item.id),
                            checked: false,
                            tooltip: 'Mark $productName bought',
                            onTap: onToggleBuy,
                          ),
                        Expanded(child: info),
                      ],
                    ),
                    const SizedBox(height: 10),
                    trailingQuantity,
                  ],
                )
              : Row(
                  children: [
                    if (!readOnly && isBuyMode)
                      _BuyCheckTarget(
                        key: ShoppingItemRowKeys.buyCheckbox(item.id),
                        checked: false,
                        tooltip: 'Mark $productName bought',
                        onTap: onToggleBuy,
                      ),
                    Expanded(child: info),
                    const SizedBox(width: 8),
                    trailingQuantity,
                  ],
                ),
        ),
        if (!readOnly && isConfirmingPrice)
          _InlineBuyPricePanel(
            itemId: item.id,
            quantity: item.quantity,
            initialPrice: lastPrice,
            initialCurrency: lastCurrency ?? ShoppingCurrency.usd,
            oldPriceRef: lastPrice != null && lastCurrency != null
                ? (price: lastPrice, currency: lastCurrency)
                : null,
            rateDateNote: rateDateNote,
            isSaving: isSavingPrice,
            onConfirm: onConfirmPrice,
            onCancel: onCancelPrice,
          ),
      ],
    );

    if (readOnly || isConfirmingPrice) {
      return KeyedSubtree(
        key: ShoppingItemRowKeys.item(item.id),
        child: rowContent,
      );
    }

    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: 'Remove'): onRemove,
      },
      child: Dismissible(
        key: ShoppingItemRowKeys.item(item.id),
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
        child: rowContent,
      ),
    );
  }
}

/// Bought item row with checked 48 dp checkbox (to unbuy), bought price tag,
/// optional struck-through prior price, and inline price correction trigger.
class BoughtShoppingItemRow extends StatelessWidget {
  const BoughtShoppingItemRow({
    super.key,
    required this.item,
    required this.product,
    required this.previousPrice,
    required this.isConfirmingPrice,
    required this.isSavingPrice,
    required this.onUnbuy,
    required this.onStartCorrect,
    required this.onConfirmPrice,
    required this.onCancelPrice,
    this.rateDateNote,
    this.readOnly = false,
  });

  final ShoppingListItem item;
  final Product? product;
  final ShoppingPriceRef? previousPrice;
  final bool isConfirmingPrice;
  final bool isSavingPrice;
  final VoidCallback onUnbuy;
  final VoidCallback onStartCorrect;
  final Future<String?> Function(Decimal price, ShoppingCurrency currency)
  onConfirmPrice;
  final VoidCallback onCancelPrice;
  final String? rateDateNote;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final productName = product?.name ?? 'Product';
    final unit = product?.unit ?? ProductUnit.unit;
    final boughtPrice = item.boughtPrice;
    final boughtCurrency = item.boughtCurrency;
    final showPrevious =
        previousPrice != null &&
        boughtPrice != null &&
        boughtCurrency != null &&
        (previousPrice!.price != boughtPrice ||
            previousPrice!.currency != boughtCurrency);

    final subtotalText = (boughtPrice != null && boughtCurrency != null)
        ? formatShoppingMoney(
            roundHalfEven(
              boughtPrice * item.quantity,
              scale: shoppingPriceScale,
            ),
            boughtCurrency,
          )
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!readOnly)
                _BuyCheckTarget(
                  key: ShoppingItemRowKeys.buyCheckbox(item.id),
                  checked: true,
                  tooltip: 'Return $productName to pending',
                  onTap: onUnbuy,
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(productName, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '× ${formatItemQuantity(item.quantity)} ${unit.wireValue}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (boughtPrice != null && boughtCurrency != null)
                          PriceTag(
                            text:
                                '${formatShoppingMoney(boughtPrice, boughtCurrency)} / unit',
                          ),
                      ],
                    ),
                    if (showPrevious || subtotalText != null) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (showPrevious)
                            Text(
                              formatShoppingMoney(
                                previousPrice!.price,
                                previousPrice!.currency,
                              ),
                              style:
                                  AhorraTheme.money(
                                    theme.textTheme.bodyMedium,
                                  )?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                            ),
                          if (subtotalText != null)
                            Text(
                              subtotalText,
                              style: AhorraTheme.money(
                                theme.textTheme.titleMedium,
                              )?.copyWith(fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (!readOnly)
                IconButton(
                  key: ShoppingItemRowKeys.correctBoughtPriceButton(item.id),
                  onPressed: onStartCorrect,
                  tooltip: 'Correct price',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
            ],
          ),
        ),
        if (!readOnly && isConfirmingPrice)
          _InlineBuyPricePanel(
            itemId: item.id,
            quantity: item.quantity,
            initialPrice: boughtPrice ?? product?.lastPrice,
            initialCurrency:
                boughtCurrency ??
                product?.lastPriceCurrency ??
                ShoppingCurrency.usd,
            oldPriceRef:
                previousPrice ??
                (boughtPrice != null && boughtCurrency != null
                    ? (price: boughtPrice, currency: boughtCurrency)
                    : null),
            rateDateNote: rateDateNote,
            isSaving: isSavingPrice,
            onConfirm: onConfirmPrice,
            onCancel: onCancelPrice,
          ),
      ],
    );
  }
}

class _BuyCheckTarget extends StatelessWidget {
  const _BuyCheckTarget({
    super.key,
    required this.checked,
    required this.tooltip,
    required this.onTap,
  });

  final bool checked;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Semantics(
      button: true,
      checked: checked,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: checked
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: checked
                        ? theme.colorScheme.primary
                        : colors.outlineControl,
                    width: 1.8,
                  ),
                ),
                child: checked
                    ? Icon(
                        Icons.check,
                        size: 16,
                        color: theme.colorScheme.onPrimary,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineBuyPricePanel extends StatefulWidget {
  const _InlineBuyPricePanel({
    required this.itemId,
    required this.quantity,
    required this.initialPrice,
    required this.initialCurrency,
    required this.oldPriceRef,
    this.rateDateNote,
    required this.isSaving,
    required this.onConfirm,
    required this.onCancel,
  });

  final String itemId;
  final Decimal quantity;
  final Decimal? initialPrice;
  final ShoppingCurrency initialCurrency;
  final ShoppingPriceRef? oldPriceRef;
  final String? rateDateNote;
  final bool isSaving;
  final Future<String?> Function(Decimal price, ShoppingCurrency currency)
  onConfirm;
  final VoidCallback onCancel;

  @override
  State<_InlineBuyPricePanel> createState() => _InlineBuyPricePanelState();
}

class _InlineBuyPricePanelState extends State<_InlineBuyPricePanel> {
  late final TextEditingController _priceController;
  late ShoppingCurrency _currency;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _currency = widget.initialCurrency;
    _priceController = TextEditingController(
      text: widget.initialPrice == null
          ? ''
          : formatVeDecimal(widget.initialPrice!, decimals: shoppingPriceScale),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 150),
      );
    });
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  Decimal? _tryParseValidPrice() {
    try {
      return parseProductPrice(_priceController.text);
    } on BusinessRuleException {
      return null;
    }
  }

  Future<void> _submit() async {
    if (widget.isSaving) return;

    final Decimal parsed;
    try {
      parsed = parseProductPrice(_priceController.text);
    } on BusinessRuleException catch (exception) {
      setState(() => _errorText = mapShoppingError(exception));
      return;
    }

    final error = await widget.onConfirm(parsed, _currency);
    if (!mounted || error == null) return;
    setState(() => _errorText = error);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final stackActions =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final parsedPrice = _tryParseValidPrice();
    final subtotal = parsedPrice == null
        ? null
        : formatShoppingMoney(
            roundHalfEven(
              parsedPrice * widget.quantity,
              scale: shoppingPriceScale,
            ),
            _currency,
          );
    final oldRef = widget.oldPriceRef;
    final priceChanged =
        oldRef != null &&
        parsedPrice != null &&
        (parsedPrice != oldRef.price || _currency != oldRef.currency);

    final confirmButton = FilledButton(
      key: ShoppingItemRowKeys.confirmPriceButton(widget.itemId),
      onPressed: widget.isSaving ? null : _submit,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
      ),
      child: const Text('Confirm price'),
    );

    final cancelButton = OutlinedButton(
      key: ShoppingItemRowKeys.cancelPriceButton(widget.itemId),
      onPressed: widget.isSaving ? null : widget.onCancel,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
      ),
      child: const Text('Cancel'),
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        border: Border.all(color: theme.colorScheme.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Actual unit price', style: theme.textTheme.labelLarge),
              if (subtotal != null)
                Text(
                  keepTogether('Subtotal: $subtotal'),
                  style: AhorraTheme.money(
                    theme.textTheme.bodyMedium,
                  )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final currency in ShoppingCurrency.values) ...[
                if (currency != ShoppingCurrency.values.first)
                  const SizedBox(width: 8),
                Expanded(
                  child: _CurrencyChipButton(
                    key: ShoppingItemRowKeys.currencyOption(
                      widget.itemId,
                      currency,
                    ),
                    label: currency == ShoppingCurrency.usd ? 'USD' : 'Bs',
                    selected: _currency == currency,
                    onTap: widget.isSaving
                        ? null
                        : () => setState(() {
                            _currency = currency;
                            _errorText = null;
                          }),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: ShoppingItemRowKeys.priceField(widget.itemId),
            controller: _priceController,
            enabled: !widget.isSaving,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            style: AhorraTheme.money(theme.textTheme.titleLarge),
            onChanged: (_) => setState(() => _errorText = null),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              prefixText: _currency == ShoppingCurrency.usd ? '\$ ' : 'Bs ',
              hintText: '0,00',
              errorText: _errorText,
              errorMaxLines: 3,
            ),
          ),
          if (priceChanged) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Previous:', style: theme.textTheme.labelMedium),
                Text(
                  formatShoppingMoney(oldRef.price, oldRef.currency),
                  key: ShoppingItemRowKeys.oldPriceStrike(widget.itemId),
                  style: AhorraTheme.money(theme.textTheme.bodyMedium)
                      ?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        decoration: TextDecoration.lineThrough,
                      ),
                ),
              ],
            ),
          ],
          if (widget.rateDateNote != null) ...[
            const SizedBox(height: 6),
            Text(
              'Using ${widget.rateDateNote}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.warning,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (stackActions) ...[
            confirmButton,
            const SizedBox(height: 8),
            cancelButton,
          ] else
            Row(
              children: [
                Expanded(child: cancelButton),
                const SizedBox(width: 8),
                Expanded(child: confirmButton),
              ],
            ),
        ],
      ),
    );
  }
}

class _CurrencyChipButton extends StatelessWidget {
  const _CurrencyChipButton({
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
    final colors = context.ahorraColors;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? theme.colorScheme.primary : colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AhorraTheme.pillRadius),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : colors.outlineControl,
              ),
            ),
            child: Center(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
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
            key: ShoppingItemRowKeys.decrementButton(itemId),
            onPressed: onDecrement,
            tooltip: 'Decrease quantity',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.remove, size: 18),
          ),
          Semantics(
            button: true,
            label: 'Quantity',
            child: InkWell(
              key: ShoppingItemRowKeys.quantityButton(itemId),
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
            key: ShoppingItemRowKeys.incrementButton(itemId),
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

/// Product name that opens the product editor when [onTap] is set.
class _ProductNameTarget extends StatelessWidget {
  const _ProductNameTarget({
    required this.productName,
    required this.style,
    required this.onTap,
  });

  final String productName;
  final TextStyle? style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final nameText = Text(productName, style: style);
    if (onTap == null) return nameText;

    return InkWell(onTap: onTap, child: nameText);
  }
}
