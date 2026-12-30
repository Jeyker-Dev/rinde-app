import 'package:ahorra_app/app/app_providers.dart';
import 'package:ahorra_app/app/app_shell.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_screen.dart';
import 'package:ahorra_app/features/accounts/presentation/create_account_screen.dart';
import 'package:ahorra_app/features/accounts/presentation/record_balance_sheet.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/create_pin_screen.dart';
import 'package:ahorra_app/features/auth/presentation/lock_providers.dart';
import 'package:ahorra_app/features/auth/presentation/login_screen.dart';
import 'package:ahorra_app/features/auth/presentation/unlock_screen.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:ahorra_app/features/expenses/presentation/add_expense_screen.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_screen.dart';
import 'package:ahorra_app/features/goals/presentation/add_contribution_sheet.dart';
import 'package:ahorra_app/features/goals/presentation/create_goal_screen.dart';
import 'package:ahorra_app/features/goals/presentation/goals_screen.dart';
import 'package:ahorra_app/features/home/presentation/home_screen.dart';
import 'package:ahorra_app/features/income/presentation/income_screen.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/domain/rate_calculations.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:ahorra_app/features/rates/presentation/rates_screen.dart';
import 'package:ahorra_app/features/settings/presentation/settings_screen.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:ahorra_app/features/shopping/presentation/list_form_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_list_detail_screen.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_recommendations_screen.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const unlock = '/unlock';
  static const createPin = '/create-pin';
  static const home = '/home';
  static const income = '/income';
  static const shopping = '/shopping';
  static const shoppingRecommendations = '/shopping/recommendations';
  static const shoppingListDetail = '/shopping/:listId';
  static String shoppingListDetailPath(String listId) => '/shopping/$listId';
  static const expenses = '/expenses';
  static const addExpense = '/expenses/add';
  static const accounts = '/accounts';
  static const createAccount = '/accounts/new';
  static const goals = '/goals';
  static const createGoal = '/goals/new';
  static const rates = '/rates';
  static const settings = '/settings';
  static const settingsPin = '/settings/pin';
}

class _AuthRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _AuthRefreshNotifier();
  ref.listen<AsyncValue<AuthStatus>>(authStateProvider, (_, _) {
    refreshNotifier.notify();
  });
  ref.listen<AsyncValue<bool>>(lockStateProvider, (_, _) {
    refreshNotifier.notify();
  });
  ref.listen<AsyncValue<bool>>(createPinPromptProvider, (_, _) {
    refreshNotifier.notify();
  });
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: AppRoutes.home,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final location = state.matchedLocation;

      if (authState.isLoading) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      final status = authState.value ?? AuthStatus.unauthenticated;
      if (status == AuthStatus.unauthenticated) {
        return location == AppRoutes.login ? null : AppRoutes.login;
      }

      final lockState = ref.read(lockStateProvider);
      if (lockState.isLoading) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      final isLocked = lockState.value ?? false;
      if (isLocked) {
        return location == AppRoutes.unlock ? null : AppRoutes.unlock;
      }

      final createPinPrompt = ref.read(createPinPromptProvider);
      if (createPinPrompt.isLoading) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      final needsCreatePin = createPinPrompt.value ?? false;
      if (needsCreatePin) {
        return location == AppRoutes.createPin ? null : AppRoutes.createPin;
      }

      if (location == AppRoutes.login ||
          location == AppRoutes.splash ||
          location == AppRoutes.unlock) {
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const Scaffold(body: SizedBox.shrink()),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.unlock,
        builder: (context, state) => const UnlockScreen(),
      ),
      GoRoute(
        path: AppRoutes.createPin,
        builder: (context, state) => CreatePinScreen(
          onFinished: () => context.go(AppRoutes.home),
          onSkip: () => context.go(AppRoutes.home),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const _HomeContainer(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.income,
                builder: (context, state) => const IncomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.shopping,
                builder: (context, state) => const _ShoppingContainer(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.expenses,
                builder: (context, state) => const _ExpensesContainer(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.goals,
                builder: (context, state) => const _GoalsContainer(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.addExpense,
        builder: (context, state) => const _AddExpenseContainer(),
      ),
      GoRoute(
        path: AppRoutes.shoppingRecommendations,
        builder: (context, state) => const _ShoppingRecommendationsContainer(),
      ),
      GoRoute(
        path: AppRoutes.shoppingListDetail,
        builder: (context, state) => _ShoppingListDetailContainer(
          listId: state.pathParameters['listId']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.accounts,
        builder: (context, state) => const _AccountsContainer(),
      ),
      GoRoute(
        path: AppRoutes.createAccount,
        builder: (context, state) => const _CreateAccountContainer(),
      ),
      GoRoute(
        path: AppRoutes.createGoal,
        builder: (context, state) => const _CreateGoalContainer(),
      ),
      GoRoute(
        path: AppRoutes.rates,
        builder: (context, state) => const RatesScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const _SettingsContainer(),
      ),
      GoRoute(
        path: AppRoutes.settingsPin,
        builder: (context, state) =>
            CreatePinScreen(onFinished: () => context.pop()),
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

class _HomeContainer extends ConsumerWidget {
  const _HomeContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);
    final current =
        ref.watch(currentRatesProvider).value ??
        const CurrentRatesSnapshot(bcv: null, usdt: null);
    final refreshState = ref.watch(ratesRefreshControllerProvider);
    final availableBalance = ref.watch(homeAvailableSummaryProvider).value;

    final oldestFetched = oldestCurrentFetchedAt(current);
    final isStale = isRateStale(oldestFetchedAt: oldestFetched, now: now);

    return HomeScreen(
      rates: HomeRatesSummary(
        bcvText: current.bcv == null
            ? '—'
            : formatVeDecimal(current.bcv!.value),
        usdtText: current.usdt == null
            ? '—'
            : formatVeDecimal(current.usdt!.value),
        ageText: oldestFetched == null
            ? 'No data'
            : formatRateAge(oldestFetched, now),
        isStale: isStale,
        isOfflineFallback: refreshState.isOfflineFallback,
      ),
      availableBalance: availableBalance,
      onOpenRates: () => context.push(AppRoutes.rates),
      onOpenAccounts: () => context.push(AppRoutes.accounts),
      onOpenSettings: () => context.push(AppRoutes.settings),
      onRefreshRates: () =>
          ref.read(ratesRefreshControllerProvider.notifier).refresh(),
    );
  }
}

class _ExpensesContainer extends ConsumerWidget {
  const _ExpensesContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);
    final current =
        ref.watch(currentRatesProvider).value ??
        const CurrentRatesSnapshot(bcv: null, usdt: null);
    final oldestFetched = oldestCurrentFetchedAt(current);
    final isStale = isRateStale(oldestFetchedAt: oldestFetched, now: now);

    return ExpensesScreen(
      repository: ref.watch(expensesRepositoryProvider),
      rates: ExpensesRatesSnapshot(
        bcvValue: current.bcv?.value,
        usdtValue: current.usdt?.value,
        ageText: oldestFetched == null
            ? 'No data'
            : formatRateAge(oldestFetched, now),
        isStale: isStale,
      ),
      onOpenRates: () => context.push(AppRoutes.rates),
      onAddExpense: () => context.push(AppRoutes.addExpense),
      onRefresh: ref.watch(syncTriggerProvider),
    );
  }
}

class _AccountsContainer extends ConsumerWidget {
  const _AccountsContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(accountsRepositoryProvider);
    final rates = ref.watch(accountsRatesProvider);
    final today = caracasToday(ref.watch(currentTimeProvider));

    return AccountsScreen(
      repository: repository,
      onCreateAccount: () => context.push(AppRoutes.createAccount),
      onRecordBalance: (account) => showRecordBalanceSheet(
        context: context,
        account: account,
        repository: repository,
        rates: rates,
        today: today,
      ),
      onRefresh: ref.watch(syncTriggerProvider),
    );
  }
}

class _CreateAccountContainer extends ConsumerWidget {
  const _CreateAccountContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CreateAccountScreen(
      repository: ref.watch(accountsRepositoryProvider),
      onSaved: () => context.pop(),
    );
  }
}

class _GoalsContainer extends ConsumerWidget {
  const _GoalsContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(goalsRepositoryProvider);
    final rates = ref.watch(goalsRatesProvider);
    final today = caracasToday(ref.watch(currentTimeProvider));

    return GoalsScreen(
      repository: repository,
      rates: rates,
      onOpenRates: () => context.push(AppRoutes.rates),
      onCreateGoal: () => context.push(AppRoutes.createGoal),
      onAddContribution: (goal) => showAddContributionSheet(
        context: context,
        goal: goal,
        repository: repository,
        rates: rates,
        today: today,
      ),
      onRefresh: ref.watch(syncTriggerProvider),
    );
  }
}

class _CreateGoalContainer extends ConsumerWidget {
  const _CreateGoalContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);

    return CreateGoalScreen(
      repository: ref.watch(goalsRepositoryProvider),
      today: caracasToday(now),
      onSaved: () => context.pop(),
    );
  }
}

class _ShoppingContainer extends ConsumerWidget {
  const _ShoppingContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(shoppingRepositoryProvider);

    return ShoppingScreen(
      repository: repository,
      onOpenList: (list) =>
          context.push(AppRoutes.shoppingListDetailPath(list.id)),
      onCreateList: () async {
        final created = await showListFormSheet(
          context: context,
          repository: repository,
        );
        if (created != null && context.mounted) {
          context.push(AppRoutes.shoppingListDetailPath(created.id));
        }
      },
      onOpenSuggestions: () => context.push(AppRoutes.shoppingRecommendations),
      onRefresh: ref.watch(syncTriggerProvider),
    );
  }
}

class _ShoppingRecommendationsContainer extends ConsumerWidget {
  const _ShoppingRecommendationsContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);
    return ShoppingRecommendationsScreen(
      repository: ref.watch(shoppingRepositoryProvider),
      todayCaracas: caracasShoppingDate(now),
      onAddPurchase: () => context.pop(),
      onOpenRates: () => context.push(AppRoutes.rates),
      onRefresh: ref.watch(syncTriggerProvider),
    );
  }
}

class _ShoppingListDetailContainer extends ConsumerWidget {
  const _ShoppingListDetailContainer({required this.listId});

  final String listId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);
    return ShoppingListDetailScreen(
      listId: listId,
      repository: ref.watch(shoppingRepositoryProvider),
      expenseGateway: ref.watch(shoppingExpenseGatewayProvider),
      rates: ref.watch(shoppingRatesProvider),
      todayCaracas: caracasShoppingDate(now),
      onOpenList: (created) =>
          context.push(AppRoutes.shoppingListDetailPath(created.id)),
      onOpenRates: () => context.push(AppRoutes.rates),
      onRefresh: ref.watch(syncTriggerProvider),
    );
  }
}

class _SettingsContainer extends ConsumerWidget {
  const _SettingsContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasPin = ref.watch(hasPinProvider).value ?? false;

    return SettingsScreen(
      hasPin: hasPin,
      onOpenAccounts: () => context.push(AppRoutes.accounts),
      onConfigurePin: () => context.push(AppRoutes.settingsPin),
      onLogOut: () => ref.read(authStateProvider.notifier).signOut(),
    );
  }
}

class _AddExpenseContainer extends ConsumerWidget {
  const _AddExpenseContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);
    final current =
        ref.watch(currentRatesProvider).value ??
        const CurrentRatesSnapshot(bcv: null, usdt: null);

    return AddExpenseScreen(
      repository: ref.watch(expensesRepositoryProvider),
      bcvRate: current.bcv?.value,
      todayCaracas: caracasToday(now),
      onSaved: () => context.pop(),
    );
  }
}
