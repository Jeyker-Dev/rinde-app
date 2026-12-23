import 'package:ahorra_app/core/errors/business_rule_exception.dart';

/// Thrown when a product name is blank or outside the 1..80 character limit.
final class InvalidProductNameException extends BusinessRuleException {
  const InvalidProductNameException()
    : super('Product name must be between 1 and 80 characters.');
}

/// Thrown when a product price is zero, negative, or rounds to zero at 2 decimals.
final class InvalidProductPriceException extends BusinessRuleException {
  const InvalidProductPriceException()
    : super('Product price must be greater than zero.');
}

/// Thrown when only one of price or currency is provided for a product.
final class IncompleteProductPriceException extends BusinessRuleException {
  const IncompleteProductPriceException()
    : super('Price and currency must be provided together.');
}

/// Thrown when another product already uses the same name (case-insensitive).
final class ProductNameTakenException extends BusinessRuleException {
  const ProductNameTakenException()
    : super('A product with this name already exists.');
}

/// Thrown when a referenced product does not exist locally.
final class ProductNotFoundException extends BusinessRuleException {
  const ProductNotFoundException() : super('Product not found.');
}

/// Thrown when an archived product is added to a shopping list.
final class ProductArchivedException extends BusinessRuleException {
  const ProductArchivedException()
    : super('Archived products cannot be added to a shopping list.');
}

/// Thrown when the unit of a product that is in an active shopping list or
/// template is changed, because its existing quantities would change meaning.
final class ProductUnitLockedException extends BusinessRuleException {
  const ProductUnitLockedException()
    : super(
        "A product's unit can't change while it is in a shopping list or template.",
      );
}

/// Thrown when a shopping list with bought items is turned into a template.
final class ListWithBoughtItemsNotTemplateException
    extends BusinessRuleException {
  const ListWithBoughtItemsNotTemplateException()
    : super('A list with bought items cannot become a template.');
}

/// Thrown when a shopping list name is blank or outside the 1..80 character limit.
final class InvalidShoppingListNameException extends BusinessRuleException {
  const InvalidShoppingListNameException()
    : super('Shopping list name must be between 1 and 80 characters.');
}

/// Thrown when a referenced shopping list does not exist locally.
final class ShoppingListNotFoundException extends BusinessRuleException {
  const ShoppingListNotFoundException() : super('Shopping list not found.');
}

/// Thrown when trying to mutate a closed shopping list.
final class ShoppingListClosedException extends BusinessRuleException {
  const ShoppingListClosedException()
    : super('Closed shopping lists cannot be modified.');
}

/// Thrown when trying to mutate a deleted shopping list.
final class ShoppingListDeletedException extends BusinessRuleException {
  const ShoppingListDeletedException()
    : super('Deleted shopping lists cannot be modified.');
}

/// Thrown when trying to close a store template.
final class ShoppingTemplateCannotBeClosedException
    extends BusinessRuleException {
  const ShoppingTemplateCannotBeClosedException()
    : super('Templates cannot be closed. Start a new purchase instead.');
}

/// Thrown when trying to start a purchase from a list that is not a template.
final class ShoppingListNotTemplateException extends BusinessRuleException {
  const ShoppingListNotTemplateException()
    : super('Only store templates can start a new purchase.');
}

/// Thrown when an item quantity is zero, negative, or rounds to zero at 3 decimals.
final class InvalidItemQuantityException extends BusinessRuleException {
  const InvalidItemQuantityException()
    : super('Quantity must be greater than zero.');
}

/// Thrown when a user-entered item quantity cannot be parsed as a valid decimal.
final class InvalidItemQuantityFormatException extends BusinessRuleException {
  const InvalidItemQuantityFormatException() : super('Enter a valid quantity.');
}

/// Thrown when adding a product that already exists on the same shopping list.
final class DuplicateListItemException extends BusinessRuleException {
  const DuplicateListItemException()
    : super('This product is already in the shopping list.');
}

/// Thrown when a referenced shopping list item does not exist locally.
final class ShoppingListItemNotFoundException extends BusinessRuleException {
  const ShoppingListItemNotFoundException()
    : super('Shopping list item not found.');
}

/// Thrown when a user-entered product price cannot be parsed as a valid 2-decimal number.
final class InvalidProductPriceFormatException extends BusinessRuleException {
  const InvalidProductPriceFormatException()
    : super('Enter a valid price (up to 2 decimals).');
}

/// Thrown when buying an item that has no explicit price and no product last price.
final class ProductPriceRequiredException extends BusinessRuleException {
  const ProductPriceRequiredException()
    : super('Enter a unit price before marking this item as bought.');
}

/// Thrown when no valid BCV or USDT rate is stored at purchase time.
final class ShoppingRatesUnavailableException extends BusinessRuleException {
  const ShoppingRatesUnavailableException()
    : super("Today's BCV and USDT rates are required before buying.");
}

/// Thrown when trying to edit or remove an item that is already marked bought.
final class ShoppingItemAlreadyBoughtException extends BusinessRuleException {
  const ShoppingItemAlreadyBoughtException()
    : super('Bought items cannot be modified or removed.');
}

/// Thrown when a rule requires a bought item but the item is still pending.
final class ShoppingItemAlreadyPendingException extends BusinessRuleException {
  const ShoppingItemAlreadyPendingException()
    : super('This item is already pending.');
}

/// Thrown when closing a shopping list that has no bought items.
final class NothingBoughtException extends BusinessRuleException {
  const NothingBoughtException()
    : super('Buy at least one item to close the list');
}

/// Thrown when closing a shopping list without choosing an expense category.
final class ShoppingExpenseCategoryRequiredException
    extends BusinessRuleException {
  const ShoppingExpenseCategoryRequiredException()
    : super('Select a category to close the list.');
}

/// Thrown when the BCV rate in force on the expense date is missing while
/// closing a list with mixed currencies.
final class CloseRatesUnavailableException extends BusinessRuleException {
  const CloseRatesUnavailableException()
    : super('BCV rate for this date is required to close mixed currencies.');
}
