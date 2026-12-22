import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _largeTextScaleThreshold = 1.5;

/// Offline-first shopping tab listing open shopping lists read from Drift.
class ShoppingScreen extends ConsumerWidget {
  const ShoppingScreen({
    super.key,
    required this.repository,
    required this.onOpenList,
    required this.onCreateList,
    this.onOpenSuggestions,
    this.onRefresh,
  });

  static const skeletonKey = Key('shopping_loading_skeleton');
  static const suggestionsButtonKey = Key('shopping_suggestions_button');

  final ShoppingRepository repository;
  final ValueChanged<ShoppingList> onOpenList;
  final VoidCallback onCreateList;
  final VoidCallback? onOpenSuggestions;
  final Future<void> Function()? onRefresh;

  static Future<void> _noopRefresh() async {}

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesAsync = ref.watch(shoppingTemplatesProvider(repository));
    final purchasesAsync = ref.watch(openShoppingPurchasesProvider(repository));
    final isInitialLoading =
        (templatesAsync.isLoading && !templatesAsync.hasValue) ||
        (purchasesAsync.isLoading && !purchasesAsync.hasValue);
    final templates = templatesAsync.value ?? const <ShoppingList>[];
    final purchases = purchasesAsync.value ?? const <ShoppingList>[];
    final hasError = templatesAsync.hasError || purchasesAsync.hasError;
    final isEmpty =
        !isInitialLoading &&
        !hasError &&
        templates.isEmpty &&
        purchases.isEmpty;
    final stackHeaderActions =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Shopping',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            key: ShoppingScreen.suggestionsButtonKey,
            onPressed: onOpenSuggestions,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: const Text('Suggestions'),
          ),
          if (!isInitialLoading && !hasError && !isEmpty && !stackHeaderActions)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _NewListButton(onPressed: onCreateList),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: onRefresh ?? _noopRefresh,
        child: _buildBody(
          context: context,
          templates: templates,
          purchases: purchases,
          isInitialLoading: isInitialLoading,
          hasError: hasError,
          isEmpty: isEmpty,
          stackHeaderActions: stackHeaderActions,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required List<ShoppingList> templates,
    required List<ShoppingList> purchases,
    required bool isInitialLoading,
    required bool hasError,
    required bool isEmpty,
    required bool stackHeaderActions,
  }) {
    if (isInitialLoading) {
      return const _ShoppingSkeleton(key: ShoppingScreen.skeletonKey);
    }

    if (hasError) {
      return const _ShoppingErrorState();
    }

    if (isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: [_EmptyShoppingState(onCreateList: onCreateList)],
      );
    }

    final sectionStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (stackHeaderActions) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: _NewListButton(onPressed: onCreateList),
          ),
          const SizedBox(height: 12),
        ],
        if (templates.isNotEmpty) ...[
          Text('Templates', style: sectionStyle),
          const SizedBox(height: 8),
          for (var i = 0; i < templates.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _ShoppingListCard(
              list: templates[i],
              repository: repository,
              onTap: () => onOpenList(templates[i]),
            ),
          ],
          if (purchases.isNotEmpty) const SizedBox(height: 20),
        ],
        if (purchases.isNotEmpty) ...[
          if (templates.isNotEmpty) ...[
            Text('Open purchases', style: sectionStyle),
            const SizedBox(height: 8),
          ],
          for (var i = 0; i < purchases.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _ShoppingListCard(
              list: purchases[i],
              repository: repository,
              onTap: () => onOpenList(purchases[i]),
            ),
          ],
        ],
      ],
    );
  }
}

class _NewListButton extends StatelessWidget {
  const _NewListButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
      ),
      icon: const Icon(Icons.add),
      label: const Text('New list'),
    );
  }
}

class _ShoppingListCard extends ConsumerWidget {
  const _ShoppingListCard({
    required this.list,
    required this.repository,
    required this.onTap,
  });

  final ShoppingList list;
  final ShoppingRepository repository;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final itemsAsync = ref.watch(
      shoppingListItemsProvider((repository: repository, listId: list.id)),
    );
    final pendingRemovalIds = ref.watch(pendingItemRemovalsProvider);
    final pendingCount = (itemsAsync.value ?? const <ShoppingListItem>[])
        .where(
          (item) =>
              item.status == ShoppingItemStatus.pending &&
              !pendingRemovalIds.contains(item.id),
        )
        .length;

    return Material(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                if (list.isTemplate) ...[
                  Icon(
                    Icons.bookmark_outline,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(list.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        formatItemCount(pendingCount),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  Icons.chevron_right,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyShoppingState extends StatelessWidget {
  const _EmptyShoppingState({required this.onCreateList});

  final VoidCallback onCreateList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.surfaceHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.shopping_cart_outlined,
              size: 36,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No shopping lists yet',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Create a list to add products and quantities before going to the store.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 200, minHeight: 48),
            child: FilledButton.icon(
              onPressed: onCreateList,
              icon: const Icon(Icons.add),
              label: const Text('Create list'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShoppingErrorState extends StatelessWidget {
  const _ShoppingErrorState();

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
                  'Could not load shopping lists.',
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

class _ShoppingSkeleton extends StatelessWidget {
  const _ShoppingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: const [
        SkeletonBox(height: 76),
        SizedBox(height: 12),
        SkeletonBox(height: 76),
        SizedBox(height: 12),
        SkeletonBox(height: 76),
      ],
    );
  }
}
