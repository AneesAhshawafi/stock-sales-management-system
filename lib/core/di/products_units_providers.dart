import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/products_units/data/datasources/products_dao.dart';
import '../../features/products_units/data/datasources/units_dao.dart';
import '../../features/products_units/data/repositories/products_repository_impl.dart';
import '../../features/products_units/data/repositories/units_repository_impl.dart';
import '../../features/products_units/domain/repositories/products_repository.dart';
import '../../features/products_units/domain/repositories/units_repository.dart';
import '../../features/products_units/domain/usecases/create_unit_usecase.dart';
import '../../features/products_units/domain/usecases/get_product_by_id_usecase.dart';
import '../../features/products_units/domain/usecases/get_products_usecase.dart';
import '../../features/products_units/domain/usecases/get_units_usecase.dart';
import '../../features/products_units/domain/usecases/save_product_usecase.dart';
import '../../features/products_units/domain/usecases/toggle_product_active_usecase.dart';
import '../../features/products_units/domain/usecases/toggle_unit_active_usecase.dart';
import 'core_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides [UnitsDao] backed by [appDatabaseProvider].
final unitsDaoProvider = FutureProvider<UnitsDao>((ref) async {
  final db = await ref.watch(appDatabaseProvider.future);
  return UnitsDao(db);
}, retry: _noRetry);

/// Provides [ProductsDao] backed by [appDatabaseProvider].
final productsDaoProvider = FutureProvider<ProductsDao>((ref) async {
  final db = await ref.watch(appDatabaseProvider.future);
  return ProductsDao(db);
}, retry: _noRetry);

/// Provides the [UnitsRepository] implementation.
final unitsRepositoryProvider = FutureProvider<UnitsRepository>((ref) async {
  final dao = await ref.watch(unitsDaoProvider.future);
  return UnitsRepositoryImpl(dao);
}, retry: _noRetry);

/// Provides the [ProductsRepository] implementation.
final productsRepositoryProvider = FutureProvider<ProductsRepository>((
  ref,
) async {
  final dao = await ref.watch(productsDaoProvider.future);
  return ProductsRepositoryImpl(dao);
}, retry: _noRetry);

/// Provides [GetUnitsUseCase].
final getUnitsUseCaseProvider = FutureProvider<GetUnitsUseCase>((ref) async {
  final repository = await ref.watch(unitsRepositoryProvider.future);
  return GetUnitsUseCase(repository);
}, retry: _noRetry);

/// Provides [CreateUnitUseCase].
final createUnitUseCaseProvider = FutureProvider<CreateUnitUseCase>((
  ref,
) async {
  final repository = await ref.watch(unitsRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return CreateUnitUseCase(repository, clock);
}, retry: _noRetry);

/// Provides [ToggleUnitActiveUseCase].
final toggleUnitActiveUseCaseProvider = FutureProvider<ToggleUnitActiveUseCase>(
  (ref) async {
    final repository = await ref.watch(unitsRepositoryProvider.future);
    return ToggleUnitActiveUseCase(repository);
  },
  retry: _noRetry,
);

/// Provides [GetProductsUseCase].
final getProductsUseCaseProvider = FutureProvider<GetProductsUseCase>((
  ref,
) async {
  final repository = await ref.watch(productsRepositoryProvider.future);
  return GetProductsUseCase(repository);
}, retry: _noRetry);

/// Provides [GetProductByIdUseCase].
final getProductByIdUseCaseProvider = FutureProvider<GetProductByIdUseCase>((
  ref,
) async {
  final repository = await ref.watch(productsRepositoryProvider.future);
  return GetProductByIdUseCase(repository);
}, retry: _noRetry);

/// Provides [SaveProductUseCase].
final saveProductUseCaseProvider = FutureProvider<SaveProductUseCase>((
  ref,
) async {
  final productsRepository = await ref.watch(productsRepositoryProvider.future);
  final unitsRepository = await ref.watch(unitsRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return SaveProductUseCase(productsRepository, unitsRepository, clock);
}, retry: _noRetry);

/// Provides [ToggleProductActiveUseCase].
final toggleProductActiveUseCaseProvider =
    FutureProvider<ToggleProductActiveUseCase>((ref) async {
      final productsRepository = await ref.watch(
        productsRepositoryProvider.future,
      );
      final clock = ref.watch(clockProvider);
      return ToggleProductActiveUseCase(productsRepository, clock);
    }, retry: _noRetry);
