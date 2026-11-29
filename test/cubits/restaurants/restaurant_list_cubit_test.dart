/// Unit tests for RestaurantListCubit.
/// Type: unit (repository mocked with mocktail).
/// Oracle: cursor-pagination plan §Phase 3 (3.3 cubit rules, 3.6 cases) — page
///   size 24; loadMore guard (ignored unless Loaded with hasMore and no request
///   in flight); synchronous isLoadingMore emit before awaiting; loadMore failure
///   keeps items + sets loadMoreFailed and never emits Failure; first-page
///   failures emit Failure. Stale-page drop from the loadMore dartdoc.
/// Covers: fetchFirstPage success / failure (with and without code) /
///   isClosed-guard pre-Loaded; loadMore append, guards (loading, no more,
///   not Loaded), double trigger, failure flag, retry after failure, page
///   dropped when the list was reloaded meanwhile.
/// Not yet covered: catch-block isClosed guards (closing the cubit between throw
///   and catch is not realistically testable with blocTest).
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/cubits/restaurants/restaurant_list_cubit.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';

class MockRestaurantRepository extends Mock implements RestaurantRepository {}

/// Plan §Key decisions: restaurants are requested 24 per page.
const _pageSize = 24;

void main() {
  late MockRestaurantRepository repo;

  setUp(() => repo = MockRestaurantRepository());

  final r1 = _buildRestaurant('r1');
  final r2 = _buildRestaurant('r2');
  final r3 = _buildRestaurant('r3');

  // Page one: r1 + r2, more to come. Page two: r3, the last page.
  final firstPage = PagedResult(
    items: [r1, r2],
    meta: const PageMeta(nextCursor: 'c1', hasMore: true, total: 3),
  );
  final secondPage = PagedResult(
    items: [r3],
    meta: const PageMeta(hasMore: false, total: 3),
  );
  final loadedFirst = PagedList<RestaurantModel>(
    items: [r1, r2],
    nextCursor: 'c1',
    hasMore: true,
    total: 3,
  );

  group('fetchFirstPage', () {
    blocTest<RestaurantListCubit, RestaurantListState>(
      'emits [Loading, Loaded] with the first page as a PagedList',
      setUp: () => when(
        () => repo.getPage(limit: _pageSize),
      ).thenAnswer((_) async => firstPage),
      build: () => RestaurantListCubit(repo),
      act: (cubit) => cubit.fetchFirstPage(),
      expect: () => [
        const RestaurantListLoading(),
        RestaurantListLoaded(loadedFirst),
      ],
      verify: (_) => verify(() => repo.getPage(limit: _pageSize)).called(1),
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'emits [Loading, Failure] carrying message and code when the fetch throws',
      setUp: () => when(() => repo.getPage(limit: _pageSize)).thenThrow(
        const AppException(
          message: 'Server error',
          statusCode: 500,
          code: 'INTERNAL',
        ),
      ),
      build: () => RestaurantListCubit(repo),
      act: (cubit) => cubit.fetchFirstPage(),
      expect: () => const [
        RestaurantListLoading(),
        RestaurantListFailure('Server error', code: 'INTERNAL'),
      ],
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'emits [Loading, Failure] carrying null code when AppException omits code',
      setUp: () => when(() => repo.getPage(limit: _pageSize)).thenThrow(
        const AppException(message: 'Service unavailable', statusCode: 503),
      ),
      build: () => RestaurantListCubit(repo),
      act: (cubit) => cubit.fetchFirstPage(),
      expect: () => const [
        RestaurantListLoading(),
        RestaurantListFailure('Service unavailable'),
      ],
    );
  });

  group('fetchFirstPage isClosed-guard', () {
    late Completer<PagedResult<RestaurantModel>> fetchCompleter;

    blocTest<RestaurantListCubit, RestaurantListState>(
      'emits only [Loading] when closed before the fetch result arrives',
      setUp: () {
        fetchCompleter = Completer();
        when(
          () => repo.getPage(limit: _pageSize),
        ).thenAnswer((_) => fetchCompleter.future);
      },
      build: () => RestaurantListCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetchFirstPage());
        await cubit.close();
        fetchCompleter.complete(firstPage);
      },
      expect: () => const [RestaurantListLoading()],
    );
  });

  group('loadMore', () {
    blocTest<RestaurantListCubit, RestaurantListState>(
      'emits isLoadingMore, then appends the next page with its meta',
      setUp: () => when(
        () => repo.getPage(cursor: 'c1', limit: _pageSize),
      ).thenAnswer((_) async => secondPage),
      build: () => RestaurantListCubit(repo),
      seed: () => RestaurantListLoaded(loadedFirst),
      act: (cubit) => cubit.loadMore(),
      expect: () => [
        RestaurantListLoaded(loadedFirst.copyWith(isLoadingMore: true)),
        RestaurantListLoaded(
          PagedList<RestaurantModel>(
            items: [r1, r2, r3],
            hasMore: false,
            total: 3,
          ),
        ),
      ],
      verify: (_) =>
          verify(() => repo.getPage(cursor: 'c1', limit: _pageSize)).called(1),
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'is ignored while a next page is already loading',
      build: () => RestaurantListCubit(repo),
      seed: () =>
          RestaurantListLoaded(loadedFirst.copyWith(isLoadingMore: true)),
      act: (cubit) => cubit.loadMore(),
      expect: () => const <RestaurantListState>[],
      verify: (_) => verifyNever(
        () => repo.getPage(
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
        ),
      ),
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'is ignored when there are no more pages',
      build: () => RestaurantListCubit(repo),
      seed: () => RestaurantListLoaded(
        PagedList<RestaurantModel>(items: [r1], hasMore: false, total: 1),
      ),
      act: (cubit) => cubit.loadMore(),
      expect: () => const <RestaurantListState>[],
      verify: (_) => verifyNever(
        () => repo.getPage(
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
        ),
      ),
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'is ignored before the first page has loaded',
      build: () => RestaurantListCubit(repo),
      act: (cubit) => cubit.loadMore(),
      expect: () => const <RestaurantListState>[],
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'two triggers in the same frame send one request',
      setUp: () => when(
        () => repo.getPage(cursor: 'c1', limit: _pageSize),
      ).thenAnswer((_) async => secondPage),
      build: () => RestaurantListCubit(repo),
      seed: () => RestaurantListLoaded(loadedFirst),
      act: (cubit) {
        unawaited(cubit.loadMore());
        return cubit.loadMore();
      },
      verify: (_) =>
          verify(() => repo.getPage(cursor: 'c1', limit: _pageSize)).called(1),
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'on failure keeps the items and sets loadMoreFailed — never Failure',
      setUp: () => when(
        () => repo.getPage(cursor: 'c1', limit: _pageSize),
      ).thenThrow(const AppException(message: 'boom', statusCode: 500)),
      build: () => RestaurantListCubit(repo),
      seed: () => RestaurantListLoaded(loadedFirst),
      act: (cubit) => cubit.loadMore(),
      expect: () => [
        RestaurantListLoaded(loadedFirst.copyWith(isLoadingMore: true)),
        RestaurantListLoaded(loadedFirst.copyWith(loadMoreFailed: true)),
      ],
    );

    blocTest<RestaurantListCubit, RestaurantListState>(
      'retries after a failure (clears the flag while loading)',
      setUp: () => when(
        () => repo.getPage(cursor: 'c1', limit: _pageSize),
      ).thenAnswer((_) async => secondPage),
      build: () => RestaurantListCubit(repo),
      seed: () =>
          RestaurantListLoaded(loadedFirst.copyWith(loadMoreFailed: true)),
      act: (cubit) => cubit.loadMore(),
      expect: () => [
        RestaurantListLoaded(loadedFirst.copyWith(isLoadingMore: true)),
        RestaurantListLoaded(
          PagedList<RestaurantModel>(
            items: [r1, r2, r3],
            hasMore: false,
            total: 3,
          ),
        ),
      ],
    );
  });

  group('loadMore stale result', () {
    late Completer<PagedResult<RestaurantModel>> nextPageCompleter;

    // loadMore dartdoc: a page requested before a reload (e.g. locale change)
    // must not be appended to the reloaded list.
    blocTest<RestaurantListCubit, RestaurantListState>(
      'drops the next page when the list was reloaded while it was in flight',
      setUp: () {
        nextPageCompleter = Completer();
        when(
          () => repo.getPage(cursor: 'c1', limit: _pageSize),
        ).thenAnswer((_) => nextPageCompleter.future);
        when(
          () => repo.getPage(limit: _pageSize),
        ).thenAnswer((_) async => firstPage);
      },
      build: () => RestaurantListCubit(repo),
      seed: () => RestaurantListLoaded(loadedFirst),
      act: (cubit) async {
        unawaited(cubit.loadMore());
        await cubit.fetchFirstPage();
        nextPageCompleter.complete(secondPage);
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        RestaurantListLoaded(loadedFirst.copyWith(isLoadingMore: true)),
        const RestaurantListLoading(),
        RestaurantListLoaded(loadedFirst),
      ],
    );
  });
}

/// Builds a minimal restaurant fixture with the given [id].
RestaurantModel _buildRestaurant(String id) => RestaurantModel(
  id: id,
  name: 'Bistro $id',
  description: 'A cozy spot.',
  address: '1 Test Lane',
  phone: '555-0001',
  capacity: 20,
  logoUrl: 'https://example.com/logo.png',
  coverImageUrl: 'https://example.com/cover.png',
);
