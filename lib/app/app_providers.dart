import 'package:ahorra_app/core/db/database_provider.dart';
import 'package:ahorra_app/core/network/api_dio_provider.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/auth/data/auth_session_delegate.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/expenses/data/drift_expenses_repository.dart';
import 'package:ahorra_app/features/expenses/data/expense_sync_handlers.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

/// Composition-root overrides wiring `core/` and cross-feature ports.
final List<Override> appProviderOverrides = [
  authTokenDelegateProvider.overrideWith((ref) {
    return AuthSessionDelegate(
      tokenStore: ref.watch(tokenStoreProvider),
      authRepository: ref.watch(remoteAuthRepositoryProvider),
      onExpired: () async {
        ref.read(authStateProvider.notifier).markUnauthenticated();
      },
    );
  }),
  expensesClockProvider.overrideWith((ref) => ref.watch(clockProvider)),
];

/// Local write queue recording offline mutations for [syncEngineProvider].
final syncQueueProvider = Provider<SyncQueue>((ref) {
  return SyncQueue(ref.watch(appDatabaseProvider));
});

/// Sync engine pushing queued writes and pulling changes in FK-safe order
/// (categories before expenses).
final syncEngineProvider = Provider<SyncEngine>((ref) {
  final database = ref.watch(appDatabaseProvider);
  return SyncEngine(
    database: database,
    api: DioSyncApi(ref.watch(apiDioProvider)),
    handlers: [
      ExpenseCategorySyncHandler(database),
      ExpenseSyncHandler(database),
    ],
  );
});

/// Offline-first repository for expenses and expense categories.
final expensesRepositoryProvider = Provider<ExpensesRepository>((ref) {
  return DriftExpensesRepository(
    database: ref.watch(appDatabaseProvider),
    syncQueue: ref.watch(syncQueueProvider),
  );
});
