import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_expense_gateway.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _unexpectedSaveListErrorMessage = 'Could not save list. Try again.';
const _unexpectedAddProductErrorMessage = 'Could not add product. Try again.';
const _unexpectedQuantityErrorMessage = 'Could not update quantity. Try again.';
const _unexpectedCloseListErrorMessage = 'Could not close list. Try again.';

/// Current exchange-rate snapshot needed by Shopping without coupling
/// `features/shopping` to `features/rates`.
class ShoppingRatesSnapshot {
  const ShoppingRatesSnapshot({
    this.bcvValue,
    this.usdtValue,
    this.bcvValueDate,
    this.usdtValueDate,
    required this.ageText,
    required this.isStale,
    this.isOfflineFallback = false,
  });

  final Decimal? bcvValue;
  final Decimal? usdtValue;
  final DateTime? bcvValueDate;
  final DateTime? usdtValueDate;
  final String ageText;
  final bool isStale;
  final bool isOfflineFallback;

  bool get hasMissingRate =>
      bcvValue == null ||
      usdtValue == null ||
      bcvValue! <= Decimal.zero ||
      usdtValue! <= Decimal.zero;

  /// Whether both BCV and USDT rates exist and are positive (staleness does not block).
  bool get hasUsableRates => !hasMissingRate;

  /// Whether the UI should show an outdated, missing, or offline rate warning.
  bool get showsRateWarning => isOfflineFallback || isStale || hasMissingRate;

  /// Returns an English date note (using `dd/MM`) when either active rate has
  /// a `valueDate` strictly older than [todayCaracas], or `null` otherwise.
  String? olderRateDateNote(DateTime todayCaracas) {
    if (!hasUsableRates) return null;
    final today = _calendarDay(todayCaracas);
    final bcvOlder = _olderDate(bcvValueDate, today);
    final usdtOlder = _olderDate(usdtValueDate, today);
    if (bcvOlder == null && usdtOlder == null) return null;

    final formatter = DateFormat('dd/MM', 'en_US');
    if (bcvOlder != null && usdtOlder != null) {
      if (bcvOlder == usdtOlder) {
        return 'rate from ${formatter.format(bcvOlder)}';
      }
      return 'BCV rate from ${formatter.format(bcvOlder)} · '
          'USDT rate from ${formatter.format(usdtOlder)}';
    }
    if (bcvOlder != null) {
      return 'BCV rate from ${formatter.format(bcvOlder)}';
    }
    return 'USDT rate from ${formatter.format(usdtOlder!)}';
  }

  static DateTime? _olderDate(DateTime? valueDate, DateTime today) {
    if (valueDate == null) return null;
    final normalized = _calendarDay(valueDate);
    return normalized.isBefore(today) ? normalized : null;
  }

  static DateTime _calendarDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingRatesSnapshot &&
            bcvValue == other.bcvValue &&
            usdtValue == other.usdtValue &&
            bcvValueDate == other.bcvValueDate &&
            usdtValueDate == other.usdtValueDate &&
            ageText == other.ageText &&
            isStale == other.isStale &&
            isOfflineFallback == other.isOfflineFallback;
  }

  @override
  int get hashCode => Object.hash(
    bcvValue,
    usdtValue,
    bcvValueDate,
    usdtValueDate,
    ageText,
    isStale,
    isOfflineFallback,
  );
}

/// Watches non-deleted open shopping lists ordered newest first, then id.
final openShoppingListsProvider = StreamProvider.autoDispose
    .family<List<ShoppingList>, ShoppingRepository>(
      (ref, repository) => repository.watchOpenLists(),
    );

/// Watches open, non-deleted store templates ordered newest first, then id.
final shoppingTemplatesProvider = StreamProvider.autoDispose
    .family<List<ShoppingList>, ShoppingRepository>(
      (ref, repository) => repository.watchTemplates(),
    );

/// Watches open, non-deleted non-template shopping lists ordered newest first,
/// then id.
final openShoppingPurchasesProvider = StreamProvider.autoDispose
    .family<List<ShoppingList>, ShoppingRepository>(
      (ref, repository) => repository.watchOpenPurchases(),
    );

/// Watches one non-deleted shopping list for the detail screen.
final shoppingListProvider = StreamProvider.autoDispose
    .family<ShoppingList?, ({ShoppingRepository repository, String listId})>(
      (ref, args) => args.repository.watchList(args.listId),
    );

/// Watches items belonging to a shopping list ordered by creation time, then id.
final shoppingListItemsProvider = StreamProvider.autoDispose
    .family<
      List<ShoppingListItem>,
      ({ShoppingRepository repository, String listId})
    >((ref, args) => args.repository.watchListItems(args.listId));

/// Watches non-archived catalog products ordered by name, then id.
final activeProductsProvider = StreamProvider.autoDispose
    .family<List<Product>, ShoppingRepository>(
      (ref, repository) => repository.watchActiveProducts(),
    );

/// Watches purchase history records (`source = purchase`) in non-deleted lists.
final purchaseRecordsProvider = StreamProvider.autoDispose
    .family<List<PurchaseRecord>, ShoppingRepository>(
      (ref, repository) => repository.watchPurchaseRecords(),
    );

/// Watches stored purchase BCV and USDT rates keyed by `listItemId` for one list.
final shoppingListPurchaseRatesProvider = StreamProvider.autoDispose
    .family<
      Map<String, PurchaseRates>,
      ({ShoppingRepository repository, String listId})
    >((ref, args) => args.repository.watchListPurchaseRates(args.listId));

/// Arguments for [shoppingListTotalsProvider].
@immutable
class ShoppingListTotalsArgs {
  const ShoppingListTotalsArgs({
    required this.repository,
    required this.listId,
    this.rates,
  });

  final ShoppingRepository repository;
  final String listId;
  final ShoppingRatesSnapshot? rates;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingListTotalsArgs &&
            repository == other.repository &&
            listId == other.listId &&
            rates == other.rates;
  }

  @override
  int get hashCode => Object.hash(repository, listId, rates);
}

/// Computes live [ShoppingListTotals] for a shopping list from Drift streams,
/// valuing bought items with their stored purchase rates and pending items with
/// today's rates.
final shoppingListTotalsProvider = Provider.autoDispose
    .family<AsyncValue<ShoppingListTotals>, ShoppingListTotalsArgs>((
      ref,
      args,
    ) {
      final listArgs = (repository: args.repository, listId: args.listId);
      final itemsAsync = ref.watch(shoppingListItemsProvider(listArgs));
      final productsAsync = ref.watch(activeProductsProvider(args.repository));
      final purchaseRatesAsync = ref.watch(
        shoppingListPurchaseRatesProvider(listArgs),
      );
      final pendingRemovalIds = ref.watch(pendingItemRemovalsProvider);
      final bridgedRates = ref.watch(shoppingRatesBridgeProvider);
      final rates = args.rates ?? bridgedRates;

      if (itemsAsync.hasError) {
        return AsyncValue.error(
          itemsAsync.error!,
          itemsAsync.stackTrace ?? StackTrace.current,
        );
      }
      if (productsAsync.hasError) {
        return AsyncValue.error(
          productsAsync.error!,
          productsAsync.stackTrace ?? StackTrace.current,
        );
      }
      if (purchaseRatesAsync.hasError) {
        return AsyncValue.error(
          purchaseRatesAsync.error!,
          purchaseRatesAsync.stackTrace ?? StackTrace.current,
        );
      }
      if ((itemsAsync.isLoading && !itemsAsync.hasValue) ||
          (productsAsync.isLoading && !productsAsync.hasValue) ||
          (purchaseRatesAsync.isLoading && !purchaseRatesAsync.hasValue)) {
        return const AsyncValue.loading();
      }

      final products = productsAsync.value ?? const <Product>[];
      final productsById = {
        for (final product in products) product.id: product,
      };
      final visibleItems = (itemsAsync.value ?? const <ShoppingListItem>[])
          .where((item) => !pendingRemovalIds.contains(item.id))
          .toList();
      final purchaseRates =
          purchaseRatesAsync.value ?? const <String, PurchaseRates>{};
      final effectiveBcv = rates.hasUsableRates ? rates.bcvValue : null;
      final effectiveUsdt = rates.hasUsableRates ? rates.usdtValue : null;

      return AsyncValue.data(
        computeShoppingListTotals(
          items: visibleItems,
          productsById: productsById,
          bcvRate: effectiveBcv,
          usdtRate: effectiveUsdt,
          purchaseRatesByItemId: purchaseRates,
        ),
      );
    });

/// Bridges `shoppingRatesProvider` from `lib/app/` into `features/shopping`
/// without creating a cross-feature or upward import.
final shoppingRatesBridgeProvider = Provider<ShoppingRatesSnapshot>(
  (ref) => const ShoppingRatesSnapshot(ageText: 'No data', isStale: false),
);

/// Arguments for [shoppingRecommendationsProvider].
@immutable
class ShoppingRecommendationsArgs {
  const ShoppingRecommendationsArgs({
    required this.repository,
    required this.today,
    this.rates,
  });

  final ShoppingRepository repository;
  final DateTime today;
  final ShoppingRatesSnapshot? rates;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingRecommendationsArgs &&
            repository == other.repository &&
            today == other.today &&
            rates == other.rates;
  }

  @override
  int get hashCode => Object.hash(repository, today, rates);
}

/// Combined recommendations list, estimated totals, and active exchange rates.
@immutable
class ShoppingRecommendationsData {
  const ShoppingRecommendationsData({
    required this.items,
    required this.totals,
    required this.rates,
  });

  final List<ShoppingRecommendation> items;
  final ShoppingListTotals totals;
  final ShoppingRatesSnapshot rates;
}

const _recommendationsListId = 'recommendations';

/// Combines purchase history, active catalog products, and today's rates into
/// the due-soon recommendation list and its estimated totals.
final shoppingRecommendationsProvider = Provider.autoDispose
    .family<
      AsyncValue<ShoppingRecommendationsData>,
      ShoppingRecommendationsArgs
    >((ref, args) {
      final purchasesAsync = ref.watch(
        purchaseRecordsProvider(args.repository),
      );
      final productsAsync = ref.watch(activeProductsProvider(args.repository));
      final bridgedRates = ref.watch(shoppingRatesBridgeProvider);
      final rates = args.rates ?? bridgedRates;

      if (purchasesAsync.hasError) {
        return AsyncValue.error(
          purchasesAsync.error!,
          purchasesAsync.stackTrace ?? StackTrace.current,
        );
      }
      if (productsAsync.hasError) {
        return AsyncValue.error(
          productsAsync.error!,
          productsAsync.stackTrace ?? StackTrace.current,
        );
      }
      if ((purchasesAsync.isLoading && !purchasesAsync.hasValue) ||
          (productsAsync.isLoading && !productsAsync.hasValue)) {
        return const AsyncValue.loading();
      }

      final purchases = purchasesAsync.value ?? const <PurchaseRecord>[];
      final products = productsAsync.value ?? const <Product>[];
      final productsById = {
        for (final product in products) product.id: product,
      };
      final items = computeShoppingRecommendations(
        purchases: purchases,
        productsById: productsById,
        today: args.today,
      );
      final pendingItems = items
          .map(
            (rec) => ShoppingListItem(
              id: rec.productId,
              listId: _recommendationsListId,
              productId: rec.productId,
              quantity: rec.suggestedQuantity,
              status: ShoppingItemStatus.pending,
              createdAt: args.today,
              updatedAt: args.today,
            ),
          )
          .toList();

      final effectiveBcv = rates.hasUsableRates ? rates.bcvValue : null;
      final effectiveUsdt = rates.hasUsableRates ? rates.usdtValue : null;
      final totals = computeShoppingListTotals(
        items: pendingItems,
        productsById: productsById,
        bcvRate: effectiveBcv,
        usdtRate: effectiveUsdt,
        purchaseRatesByItemId: const {},
      );

      return AsyncValue.data(
        ShoppingRecommendationsData(items: items, totals: totals, rates: rates),
      );
    });

/// Watches active expense categories through [ShoppingExpenseGateway].
final shoppingExpenseCategoriesProvider = StreamProvider.autoDispose
    .family<List<ShoppingExpenseCategory>, ShoppingExpenseGateway>(
      (ref, gateway) => gateway.watchActiveCategories(),
    );

/// Tracks item IDs temporarily hidden while their undo snackbar is visible.
class PendingItemRemovalsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void hide(String itemId) {
    if (state.contains(itemId)) return;
    state = {...state, itemId};
  }

  void restore(String itemId) {
    if (!state.contains(itemId)) return;
    state = {...state}..remove(itemId);
  }
}

/// Provides item IDs awaiting snackbar close before physical deletion.
final pendingItemRemovalsProvider =
    NotifierProvider<PendingItemRemovalsNotifier, Set<String>>(
      PendingItemRemovalsNotifier.new,
    );

/// Formats pending item counts consistently (`1 item`, `2 items`, `0 items`).
String formatItemCount(int count) => count == 1 ? '1 item' : '$count items';

/// Formats a positive item quantity cleanly (whole numbers without trailing `.000`,
/// fractional quantities with 3 `es-VE` decimals).
String formatItemQuantity(Decimal quantity) {
  if (quantity == quantity.truncate()) {
    return formatVeDecimal(quantity, decimals: 0);
  }
  return formatVeDecimal(quantity, decimals: shoppingQuantityScale);
}

/// Formats [amount] with its currency prefix (`$ 1,40` or `Bs 330,00`).
String formatShoppingMoney(Decimal amount, ShoppingCurrency currency) {
  final formatted = formatVeDecimal(amount, decimals: shoppingPriceScale);
  return switch (currency) {
    ShoppingCurrency.usd => '\$ $formatted',
    ShoppingCurrency.ves => 'Bs $formatted',
  };
}

/// Maps domain rule exceptions in `shopping_errors.dart` to short English UI copy.
String mapShoppingError(BusinessRuleException exception) {
  return switch (exception) {
    InvalidShoppingListNameException() =>
      'List name must be between 1 and 80 characters.',
    ShoppingListNotFoundException() => 'Shopping list not found.',
    ShoppingListClosedException() => 'This shopping list is closed.',
    ShoppingListDeletedException() => 'This shopping list was deleted.',
    ShoppingTemplateCannotBeClosedException() =>
      'Templates cannot be closed. Start a new purchase instead.',
    ShoppingListNotTemplateException() =>
      'Only store templates can start a new purchase.',
    InvalidProductNameException() =>
      'Product name must be between 1 and 80 characters.',
    InvalidProductPriceException() =>
      'Product price must be greater than zero.',
    InvalidProductPriceFormatException() =>
      'Enter a valid price (up to 2 decimals).',
    IncompleteProductPriceException() =>
      'Price and currency must be provided together.',
    ProductPriceRequiredException() =>
      'Enter a unit price before marking this item as bought.',
    ShoppingRatesUnavailableException() =>
      "Today's BCV and USDT rates are required before buying.",
    ProductNameTakenException() => 'A product with this name already exists.',
    ProductNotFoundException() => 'Product not found.',
    ProductArchivedException() => 'Archived products cannot be added.',
    ListWithBoughtItemsNotTemplateException() =>
      'Lists with bought items cannot become templates.',
    ProductUnitLockedException() =>
      "The unit can't change while this product is in a list or template.",
    InvalidItemQuantityException() => 'Quantity must be greater than zero.',
    InvalidItemQuantityFormatException() =>
      'Enter a valid quantity (up to 3 decimals).',
    DuplicateListItemException() => 'This product is already on the list.',
    ShoppingListItemNotFoundException() => 'Item not found.',
    ShoppingItemAlreadyBoughtException() =>
      'Bought items cannot be modified or removed.',
    ShoppingItemAlreadyPendingException() => 'This item is already pending.',
    NothingBoughtException() => 'Buy at least one item to close the list',
    ShoppingExpenseCategoryRequiredException() =>
      'Select a category to close the list.',
    CloseRatesUnavailableException() =>
      'BCV rate for this date is required to close mixed currencies.',
    _ => exception.message,
  };
}

/// Submission status shared across shopping form sheets.
enum ShoppingFormStatus { idle, saving, error, success }

/// Initialization arguments for [listFormControllerProvider].
typedef ListFormInitArgs = ({
  String? listId,
  String initialName,
  bool initialIsTemplate,
});

/// Immutable form state for creating or renaming a shopping list.
@immutable
class ListFormState {
  const ListFormState({
    required this.nameText,
    required this.isTemplate,
    required this.nameError,
    required this.status,
    required this.submitError,
  });

  final String nameText;
  final bool isTemplate;
  final String? nameError;
  final ShoppingFormStatus status;
  final String? submitError;

  bool get isSaving => status == ShoppingFormStatus.saving;

  ListFormState copyWith({
    String? nameText,
    bool? isTemplate,
    String? Function()? nameError,
    ShoppingFormStatus? status,
    String? Function()? submitError,
  }) {
    return ListFormState(
      nameText: nameText ?? this.nameText,
      isTemplate: isTemplate ?? this.isTemplate,
      nameError: nameError != null ? nameError() : this.nameError,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Manages validation and persistence for creating or renaming a shopping list.
class ListFormController extends Notifier<ListFormState> {
  ListFormController(this._args);

  final ListFormInitArgs _args;

  @override
  ListFormState build() {
    return ListFormState(
      nameText: _args.initialName,
      isTemplate: _args.initialIsTemplate,
      nameError: null,
      status: ShoppingFormStatus.idle,
      submitError: null,
    );
  }

  void setNameText(String raw) {
    state = state.copyWith(
      nameText: raw,
      nameError: () => null,
      status: ShoppingFormStatus.idle,
      submitError: () => null,
    );
  }

  void setIsTemplate(bool isTemplate) {
    state = state.copyWith(
      isTemplate: isTemplate,
      status: ShoppingFormStatus.idle,
      submitError: () => null,
    );
  }

  /// Changes the kind first so a rejected kind change leaves the name intact.
  Future<ShoppingList> _saveExistingList(
    ShoppingRepository repository,
    String normalizedName,
  ) async {
    final listId = _args.listId!;
    var saved = await repository.setListKind(
      listId: listId,
      isTemplate: state.isTemplate,
    );
    if (saved.name != normalizedName) {
      saved = await repository.renameList(listId: listId, name: normalizedName);
    }
    return saved;
  }

  /// Validates and saves the list through [repository].
  Future<ShoppingList?> submit(ShoppingRepository repository) async {
    if (state.isSaving) return null;

    final String normalizedName;
    try {
      normalizedName = normalizeShoppingListName(state.nameText);
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        nameError: () => mapShoppingError(exception),
        status: ShoppingFormStatus.idle,
        submitError: () => null,
      );
      return null;
    }

    state = state.copyWith(
      nameError: () => null,
      status: ShoppingFormStatus.saving,
      submitError: () => null,
    );

    try {
      final ShoppingList saved;
      if (_args.listId != null) {
        saved = await _saveExistingList(repository, normalizedName);
      } else if (state.isTemplate) {
        saved = await repository.createTemplate(name: normalizedName);
      } else {
        saved = await repository.createList(name: normalizedName);
      }
      state = state.copyWith(status: ShoppingFormStatus.success);
      return saved;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => mapShoppingError(exception),
      );
      return null;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'shopping list form controller',
        ),
      );
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => _unexpectedSaveListErrorMessage,
      );
      return null;
    }
  }
}

/// Provides form state for creating or renaming a shopping list.
final listFormControllerProvider = NotifierProvider.autoDispose
    .family<ListFormController, ListFormState, ListFormInitArgs>(
      ListFormController.new,
    );

/// Immutable state for the add-product autocomplete sheet.
@immutable
class AddProductState {
  const AddProductState({
    required this.nameText,
    required this.unit,
    required this.nameError,
    required this.status,
    required this.submitError,
  });

  final String nameText;
  final ProductUnit unit;
  final String? nameError;
  final ShoppingFormStatus status;
  final String? submitError;

  bool get isSaving => status == ShoppingFormStatus.saving;

  AddProductState copyWith({
    String? nameText,
    ProductUnit? unit,
    String? Function()? nameError,
    ShoppingFormStatus? status,
    String? Function()? submitError,
  }) {
    return AddProductState(
      nameText: nameText ?? this.nameText,
      unit: unit ?? this.unit,
      nameError: nameError != null ? nameError() : this.nameError,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Manages product search, creation, and list insertion for [AddProductSheet].
class AddProductController extends Notifier<AddProductState> {
  AddProductController(this._listId);

  final String _listId;

  @override
  AddProductState build() {
    return const AddProductState(
      nameText: '',
      unit: ProductUnit.unit,
      nameError: null,
      status: ShoppingFormStatus.idle,
      submitError: null,
    );
  }

  void setNameText(String raw) {
    state = state.copyWith(
      nameText: raw,
      nameError: () => null,
      status: ShoppingFormStatus.idle,
      submitError: () => null,
    );
  }

  void setUnit(ProductUnit unit) {
    state = state.copyWith(
      unit: unit,
      status: ShoppingFormStatus.idle,
      submitError: () => null,
    );
  }

  /// Adds an existing active [product] with quantity 1 to the current list.
  Future<bool> addExistingProduct({
    required ShoppingRepository repository,
    required Product product,
  }) async {
    if (state.isSaving) return false;

    state = state.copyWith(
      nameError: () => null,
      status: ShoppingFormStatus.saving,
      submitError: () => null,
    );

    try {
      await repository.addItem(
        listId: _listId,
        productId: product.id,
        quantity: Decimal.one,
      );
      state = state.copyWith(status: ShoppingFormStatus.success);
      return true;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => mapShoppingError(exception),
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'add product controller',
        ),
      );
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => _unexpectedAddProductErrorMessage,
      );
      return false;
    }
  }

  /// Creates a new product with name and unit only (no price) and adds it with quantity 1.
  Future<bool> createAndAddProduct({
    required ShoppingRepository repository,
  }) async {
    if (state.isSaving) return false;

    final String normalizedName;
    try {
      normalizedName = normalizeProductName(state.nameText);
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        nameError: () => mapShoppingError(exception),
        status: ShoppingFormStatus.idle,
        submitError: () => null,
      );
      return false;
    }

    state = state.copyWith(
      nameError: () => null,
      status: ShoppingFormStatus.saving,
      submitError: () => null,
    );

    try {
      final created = await repository.createProduct(
        name: normalizedName,
        unit: state.unit,
      );
      await repository.addItem(
        listId: _listId,
        productId: created.id,
        quantity: Decimal.one,
      );
      state = state.copyWith(status: ShoppingFormStatus.success);
      return true;
    } on ProductNameTakenException catch (exception) {
      state = state.copyWith(
        nameError: () => mapShoppingError(exception),
        status: ShoppingFormStatus.error,
        submitError: () => null,
      );
      return false;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => mapShoppingError(exception),
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'add product controller',
        ),
      );
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => _unexpectedAddProductErrorMessage,
      );
      return false;
    }
  }
}

/// Provides form state for adding or creating products on a list.
final addProductControllerProvider = NotifierProvider.autoDispose
    .family<AddProductController, AddProductState, String>(
      AddProductController.new,
    );

/// Initialization arguments for [editQuantityControllerProvider].
typedef EditQuantityInitArgs = ({String itemId, String initialText});

/// Immutable form state for editing an item's quantity.
@immutable
class EditQuantityState {
  const EditQuantityState({
    required this.quantityText,
    required this.quantityError,
    required this.status,
    required this.submitError,
  });

  final String quantityText;
  final String? quantityError;
  final ShoppingFormStatus status;
  final String? submitError;

  bool get isSaving => status == ShoppingFormStatus.saving;

  EditQuantityState copyWith({
    String? quantityText,
    String? Function()? quantityError,
    ShoppingFormStatus? status,
    String? Function()? submitError,
  }) {
    return EditQuantityState(
      quantityText: quantityText ?? this.quantityText,
      quantityError: quantityError != null
          ? quantityError()
          : this.quantityError,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Validates and persists decimal item quantities through [ShoppingRepository].
class EditQuantityController extends Notifier<EditQuantityState> {
  EditQuantityController(this._args);

  final EditQuantityInitArgs _args;

  @override
  EditQuantityState build() {
    return EditQuantityState(
      quantityText: _args.initialText,
      quantityError: null,
      status: ShoppingFormStatus.idle,
      submitError: null,
    );
  }

  void setQuantityText(String raw) {
    state = state.copyWith(
      quantityText: raw,
      quantityError: () => null,
      status: ShoppingFormStatus.idle,
      submitError: () => null,
    );
  }

  Future<bool> submit(ShoppingRepository repository) async {
    if (state.isSaving) return false;

    final Decimal parsedQuantity;
    try {
      parsedQuantity = parseItemQuantity(state.quantityText);
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        quantityError: () => mapShoppingError(exception),
        status: ShoppingFormStatus.idle,
        submitError: () => null,
      );
      return false;
    }

    state = state.copyWith(
      quantityError: () => null,
      status: ShoppingFormStatus.saving,
      submitError: () => null,
    );

    try {
      await repository.updateItemQuantity(
        itemId: _args.itemId,
        quantity: parsedQuantity,
      );
      state = state.copyWith(status: ShoppingFormStatus.success);
      return true;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => mapShoppingError(exception),
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'edit quantity controller',
        ),
      );
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => _unexpectedQuantityErrorMessage,
      );
      return false;
    }
  }
}

/// Provides form state for editing a pending item's exact quantity.
final editQuantityControllerProvider = NotifierProvider.autoDispose
    .family<EditQuantityController, EditQuantityState, EditQuantityInitArgs>(
      EditQuantityController.new,
    );

/// Initialization arguments for [closeListControllerProvider].
typedef CloseListInitArgs = ({String listId, DateTime todayCaracas});

/// Immutable state for the close-shopping-list sheet.
@immutable
class CloseListState {
  const CloseListState({
    required this.categoryId,
    required this.spentOn,
    required this.status,
    required this.submitError,
  });

  final String? categoryId;
  final DateTime spentOn;
  final ShoppingFormStatus status;
  final String? submitError;

  bool get isSaving => status == ShoppingFormStatus.saving;

  CloseListState copyWith({
    String? Function()? categoryId,
    DateTime? spentOn,
    ShoppingFormStatus? status,
    String? Function()? submitError,
  }) {
    return CloseListState(
      categoryId: categoryId != null ? categoryId() : this.categoryId,
      spentOn: spentOn ?? this.spentOn,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Manages category selection, expense date, and closing a list through
/// [ShoppingRepository].
class CloseListController extends Notifier<CloseListState> {
  CloseListController(this._args);

  final CloseListInitArgs _args;

  @override
  CloseListState build() {
    final normalizedToday = DateTime.utc(
      _args.todayCaracas.year,
      _args.todayCaracas.month,
      _args.todayCaracas.day,
    );
    return CloseListState(
      categoryId: null,
      spentOn: normalizedToday,
      status: ShoppingFormStatus.idle,
      submitError: null,
    );
  }

  void selectCategory(String categoryId) {
    state = state.copyWith(
      categoryId: () => categoryId,
      status: ShoppingFormStatus.idle,
      submitError: () => null,
    );
  }

  void setDate(DateTime picked, {required DateTime maxDate}) {
    final normalizedPicked = DateTime.utc(
      picked.year,
      picked.month,
      picked.day,
    );
    final normalizedMax = DateTime.utc(
      maxDate.year,
      maxDate.month,
      maxDate.day,
    );
    if (normalizedPicked.isAfter(normalizedMax)) return;
    state = state.copyWith(
      spentOn: normalizedPicked,
      status: ShoppingFormStatus.idle,
      submitError: () => null,
    );
  }

  /// Persists the closed list and its expense through [repository].
  Future<ShoppingList?> submit(ShoppingRepository repository) async {
    if (state.isSaving) return null;

    final categoryId = state.categoryId;
    if (categoryId == null || categoryId.trim().isEmpty) {
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () =>
            mapShoppingError(const ShoppingExpenseCategoryRequiredException()),
      );
      return null;
    }

    state = state.copyWith(
      status: ShoppingFormStatus.saving,
      submitError: () => null,
    );

    try {
      final closed = await repository.closeList(
        listId: _args.listId,
        categoryId: categoryId,
        spentOn: state.spentOn,
      );
      state = state.copyWith(status: ShoppingFormStatus.success);
      return closed;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => mapShoppingError(exception),
      );
      return null;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'close shopping list controller',
        ),
      );
      state = state.copyWith(
        status: ShoppingFormStatus.error,
        submitError: () => _unexpectedCloseListErrorMessage,
      );
      return null;
    }
  }
}

/// Provides form state for closing a shopping list as an expense.
final closeListControllerProvider = NotifierProvider.autoDispose
    .family<CloseListController, CloseListState, CloseListInitArgs>(
      CloseListController.new,
    );
