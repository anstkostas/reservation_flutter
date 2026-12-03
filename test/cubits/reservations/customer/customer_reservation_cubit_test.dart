/// Unit tests for CustomerReservationCubit.
/// Type: unit (repository mocked with mocktail).
/// Oracle: cursor-pagination plan §Phase 3 (3.3 cubit rules, 3.6 cases) —
///   page size 50; first pages of both views via one Loaded(upcoming, history);
///   actions emit ActionInProgress → ActionSuccess → Loaded and reload both
///   first pages (BRAIN_INDEX dual-emit gotcha); a failed action emits
///   ActionInProgress → ActionFailure → the state from before the action, so
///   the list behind the sheet is never replaced (developer requirement,
///   2026-12-01; cubit "Mutation flow" docs); loadMore guards, synchronous
///   isLoadingMore emit, failure keeps items + sets loadMoreFailed (never
///   Failure). Other-tab preservation and the stale-page drop come from the
///   loadMore dartdoc. reset (logout) starts a new session: requests from an
///   earlier session never emit (cubit "Session" docs; DECISIONS "Session
///   reset for app-level cubits").
/// Covers: fetchMine success / failure (with + null code); create, update,
///   cancel success (dual-emit, both first pages re-fetched) + failure
///   (previous Loaded restored, re-fetch skipped); re-fetch failure after a
///   successful create; loadMore append per view, guards (loading, no more,
///   not Loaded), failure flag, concurrent loadMore on both tabs, page dropped
///   when a cancel reloaded the tabs meanwhile; reset (Initial, in-flight
///   fetchMine dropped, old-session fetch landing after the new session's
///   fetch dropped, in-flight action dropped); isClosed-guard: fetchMine
///   pre-Loaded, create pre-ActionSuccess, create pre-Loaded.
/// Not yet covered: catch-block isClosed guard (all methods — closing cubit between throw
///   and catch is not realistically testable with blocTest); ActionSuccess guard for update
///   and cancel (structurally identical to create — representative coverage applied).
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/cubits/reservations/customer/customer_reservation_cubit.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/reservation_repository.dart';

class MockReservationRepository extends Mock implements ReservationRepository {}

/// Plan §Key decisions: reservations are requested 50 per page.
const _pageSize = 50;

void main() {
  late MockReservationRepository repo;

  setUp(() => repo = MockReservationRepository());

  final up1 = _buildReservation('up1', ReservationStatus.active);
  final up2 = _buildReservation('up2', ReservationStatus.active);
  final hi1 = _buildReservation('hi1', ReservationStatus.completed);
  final hi2 = _buildReservation('hi2', ReservationStatus.canceled);

  final upcomingFirstPage = PagedResult(
    items: [up1],
    meta: const PageMeta(nextCursor: 'u-c1', hasMore: true, total: 2),
  );
  final historyFirstPage = PagedResult(
    items: [hi1],
    meta: const PageMeta(nextCursor: 'h-c1', hasMore: true, total: 2),
  );
  final upcomingLoaded = PagedList<ReservationModel>(
    items: [up1],
    nextCursor: 'u-c1',
    hasMore: true,
    total: 2,
  );
  final historyLoaded = PagedList<ReservationModel>(
    items: [hi1],
    nextCursor: 'h-c1',
    hasMore: true,
    total: 2,
  );
  final loaded = CustomerReservationLoaded(
    upcoming: upcomingLoaded,
    history: historyLoaded,
  );

  void stubFirstPages() {
    when(
      () => repo.getMyReservationsPage(
        view: ReservationView.upcoming,
        limit: _pageSize,
      ),
    ).thenAnswer((_) async => upcomingFirstPage);
    when(
      () => repo.getMyReservationsPage(
        view: ReservationView.history,
        limit: _pageSize,
      ),
    ).thenAnswer((_) async => historyFirstPage);
  }

  void verifyFirstPagesFetchedOnce() {
    verify(
      () => repo.getMyReservationsPage(
        view: ReservationView.upcoming,
        limit: _pageSize,
      ),
    ).called(1);
    verify(
      () => repo.getMyReservationsPage(
        view: ReservationView.history,
        limit: _pageSize,
      ),
    ).called(1);
  }

  void verifyNoPageFetched() {
    verifyNever(
      () => repo.getMyReservationsPage(
        view: any(named: 'view'),
        cursor: any(named: 'cursor'),
        limit: any(named: 'limit'),
      ),
    );
  }

  setUpAll(() => registerFallbackValue(ReservationView.upcoming));

  group('fetchMine', () {
    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [Loading, Loaded] with the first page of both tabs',
      setUp: stubFirstPages,
      build: () => CustomerReservationCubit(repo),
      act: (cubit) => cubit.fetchMine(),
      expect: () => [const CustomerReservationLoading(), loaded],
      verify: (_) => verifyFirstPagesFetchedOnce(),
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [Loading, Failure] carrying message and code when a fetch throws',
      setUp: () {
        stubFirstPages();
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.history,
            limit: _pageSize,
          ),
        ).thenThrow(
          const AppException(
            message: 'Server error',
            statusCode: 500,
            code: 'INTERNAL',
          ),
        );
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) => cubit.fetchMine(),
      expect: () => const [
        CustomerReservationLoading(),
        CustomerReservationFailure('Server error', code: 'INTERNAL'),
      ],
    );
  });

  group('create', () {
    final scheduledAt = DateTime(2026, 8, 15, 19, 30);

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [ActionInProgress, ActionSuccess, Loaded] with fresh first pages when create succeeds',
      setUp: () {
        when(
          () => repo.create(
            restaurantId: 'rest1',
            scheduledAt: scheduledAt,
            people: 2,
          ),
        ).thenAnswer((_) async => up1);
        stubFirstPages();
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) => cubit.create(
        restaurantId: 'rest1',
        scheduledAt: scheduledAt,
        people: 2,
      ),
      expect: () => [
        const CustomerReservationActionInProgress(),
        const CustomerReservationActionSuccess(),
        loaded,
      ],
      verify: (_) {
        verify(
          () => repo.create(
            restaurantId: 'rest1',
            scheduledAt: scheduledAt,
            people: 2,
          ),
        ).called(1);
        verifyFirstPagesFetchedOnce();
      },
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [ActionInProgress, ActionFailure, previous Loaded] and skips the re-fetch when create throws',
      setUp: () =>
          when(
            () => repo.create(
              restaurantId: 'rest1',
              scheduledAt: scheduledAt,
              people: 2,
            ),
          ).thenThrow(
            const AppException(
              message: 'Conflict',
              statusCode: 409,
              code: 'CONFLICT',
            ),
          ),
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.create(
        restaurantId: 'rest1',
        scheduledAt: scheduledAt,
        people: 2,
      ),
      expect: () => [
        const CustomerReservationActionInProgress(),
        const CustomerReservationActionFailure('Conflict', code: 'CONFLICT'),
        loaded,
      ],
      verify: (_) => verifyNoPageFetched(),
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [ActionInProgress, ActionSuccess, Failure] when create succeeds but the re-fetch throws',
      setUp: () {
        when(
          () => repo.create(
            restaurantId: 'rest1',
            scheduledAt: scheduledAt,
            people: 2,
          ),
        ).thenAnswer((_) async => up1);
        when(
          () => repo.getMyReservationsPage(
            view: any(named: 'view'),
            limit: _pageSize,
          ),
        ).thenThrow(
          const AppException(
            message: 'Server error',
            statusCode: 500,
            code: 'INTERNAL',
          ),
        );
      },
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.create(
        restaurantId: 'rest1',
        scheduledAt: scheduledAt,
        people: 2,
      ),
      expect: () => const [
        CustomerReservationActionInProgress(),
        CustomerReservationActionSuccess(),
        CustomerReservationFailure('Server error', code: 'INTERNAL'),
      ],
    );
  });

  group('update', () {
    final scheduledAt = DateTime(2026, 8, 20, 20);

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [ActionInProgress, ActionSuccess, Loaded] with fresh first pages when update succeeds',
      setUp: () {
        when(
          () => repo.update(id: 'up1', scheduledAt: scheduledAt, people: 3),
        ).thenAnswer((_) async => up1);
        stubFirstPages();
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) =>
          cubit.update(id: 'up1', scheduledAt: scheduledAt, people: 3),
      expect: () => [
        const CustomerReservationActionInProgress(),
        const CustomerReservationActionSuccess(),
        loaded,
      ],
      verify: (_) {
        verify(
          () => repo.update(id: 'up1', scheduledAt: scheduledAt, people: 3),
        ).called(1);
        verifyFirstPagesFetchedOnce();
      },
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [ActionInProgress, ActionFailure, previous Loaded] and skips the re-fetch when update throws',
      setUp: () =>
          when(
            () => repo.update(id: 'up1', scheduledAt: scheduledAt, people: 3),
          ).thenThrow(
            const AppException(
              message: 'Not found',
              statusCode: 404,
              code: 'NOT_FOUND',
            ),
          ),
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) =>
          cubit.update(id: 'up1', scheduledAt: scheduledAt, people: 3),
      expect: () => [
        const CustomerReservationActionInProgress(),
        const CustomerReservationActionFailure('Not found', code: 'NOT_FOUND'),
        loaded,
      ],
      verify: (_) => verifyNoPageFetched(),
    );
  });

  group('cancel', () {
    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [ActionInProgress, ActionSuccess, Loaded] with fresh first pages when cancel succeeds',
      setUp: () {
        when(() => repo.cancel('up1')).thenAnswer((_) async {});
        stubFirstPages();
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) => cubit.cancel('up1'),
      expect: () => [
        const CustomerReservationActionInProgress(),
        const CustomerReservationActionSuccess(),
        loaded,
      ],
      verify: (_) {
        verify(() => repo.cancel('up1')).called(1);
        verifyFirstPagesFetchedOnce();
      },
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [ActionInProgress, ActionFailure, previous Loaded] and skips the re-fetch when cancel throws',
      setUp: () => when(() => repo.cancel('up1')).thenThrow(
        const AppException(
          message: 'Not found',
          statusCode: 404,
          code: 'NOT_FOUND',
        ),
      ),
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.cancel('up1'),
      expect: () => [
        const CustomerReservationActionInProgress(),
        const CustomerReservationActionFailure('Not found', code: 'NOT_FOUND'),
        loaded,
      ],
      verify: (_) => verifyNoPageFetched(),
    );
  });

  group('loadMore', () {
    final upcomingSecondPage = PagedResult(
      items: [up2],
      meta: const PageMeta(hasMore: false, total: 2),
    );
    final historySecondPage = PagedResult(
      items: [hi2],
      meta: const PageMeta(hasMore: false, total: 2),
    );
    final upcomingComplete = PagedList<ReservationModel>(
      items: [up1, up2],
      hasMore: false,
      total: 2,
    );
    final historyComplete = PagedList<ReservationModel>(
      items: [hi1, hi2],
      hasMore: false,
      total: 2,
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'appends the next upcoming page; the history slice is untouched',
      setUp: () => when(
        () => repo.getMyReservationsPage(
          view: ReservationView.upcoming,
          cursor: 'u-c1',
          limit: _pageSize,
        ),
      ).thenAnswer((_) async => upcomingSecondPage),
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.loadMore(ReservationView.upcoming),
      expect: () => [
        CustomerReservationLoaded(
          upcoming: upcomingLoaded.copyWith(isLoadingMore: true),
          history: historyLoaded,
        ),
        CustomerReservationLoaded(
          upcoming: upcomingComplete,
          history: historyLoaded,
        ),
      ],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'appends the next history page with the history cursor',
      setUp: () => when(
        () => repo.getMyReservationsPage(
          view: ReservationView.history,
          cursor: 'h-c1',
          limit: _pageSize,
        ),
      ).thenAnswer((_) async => historySecondPage),
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.loadMore(ReservationView.history),
      expect: () => [
        CustomerReservationLoaded(
          upcoming: upcomingLoaded,
          history: historyLoaded.copyWith(isLoadingMore: true),
        ),
        CustomerReservationLoaded(
          upcoming: upcomingLoaded,
          history: historyComplete,
        ),
      ],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'loads both tabs concurrently without one overwriting the other',
      setUp: () {
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.upcoming,
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        ).thenAnswer((_) async => upcomingSecondPage);
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.history,
            cursor: 'h-c1',
            limit: _pageSize,
          ),
        ).thenAnswer((_) async => historySecondPage);
      },
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => Future.wait([
        cubit.loadMore(ReservationView.upcoming),
        cubit.loadMore(ReservationView.history),
      ]),
      verify: (cubit) => expect(
        cubit.state,
        CustomerReservationLoaded(
          upcoming: upcomingComplete,
          history: historyComplete,
        ),
      ),
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'is ignored while that tab is already loading',
      build: () => CustomerReservationCubit(repo),
      seed: () => CustomerReservationLoaded(
        upcoming: upcomingLoaded.copyWith(isLoadingMore: true),
        history: historyLoaded,
      ),
      act: (cubit) => cubit.loadMore(ReservationView.upcoming),
      expect: () => const <CustomerReservationState>[],
      verify: (_) => verifyNoPageFetched(),
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'is ignored when that tab has no more pages',
      build: () => CustomerReservationCubit(repo),
      seed: () => CustomerReservationLoaded(
        upcoming: upcomingComplete,
        history: historyLoaded,
      ),
      act: (cubit) => cubit.loadMore(ReservationView.upcoming),
      expect: () => const <CustomerReservationState>[],
      verify: (_) => verifyNoPageFetched(),
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'is ignored before the first pages have loaded',
      build: () => CustomerReservationCubit(repo),
      act: (cubit) => cubit.loadMore(ReservationView.upcoming),
      expect: () => const <CustomerReservationState>[],
      verify: (_) => verifyNoPageFetched(),
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'on failure keeps the items and sets loadMoreFailed — never Failure',
      setUp: () => when(
        () => repo.getMyReservationsPage(
          view: ReservationView.upcoming,
          cursor: 'u-c1',
          limit: _pageSize,
        ),
      ).thenThrow(const AppException(message: 'boom', statusCode: 500)),
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.loadMore(ReservationView.upcoming),
      expect: () => [
        CustomerReservationLoaded(
          upcoming: upcomingLoaded.copyWith(isLoadingMore: true),
          history: historyLoaded,
        ),
        CustomerReservationLoaded(
          upcoming: upcomingLoaded.copyWith(loadMoreFailed: true),
          history: historyLoaded,
        ),
      ],
    );
  });

  group('loadMore stale result', () {
    late Completer<PagedResult<ReservationModel>> nextPageCompleter;

    // loadMore dartdoc: a page requested before the tabs were reloaded (here
    // by a cancel) must not be appended to the fresh first page.
    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'drops the next page when a cancel reloaded the tabs while it was in flight',
      setUp: () {
        nextPageCompleter = Completer();
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.upcoming,
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        ).thenAnswer((_) => nextPageCompleter.future);
        when(() => repo.cancel('up1')).thenAnswer((_) async {});
        stubFirstPages();
      },
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.loadMore(ReservationView.upcoming));
        await cubit.cancel('up1');
        nextPageCompleter.complete(
          PagedResult(
            items: [up2],
            meta: const PageMeta(hasMore: false, total: 2),
          ),
        );
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        CustomerReservationLoaded(
          upcoming: upcomingLoaded.copyWith(isLoadingMore: true),
          history: historyLoaded,
        ),
        const CustomerReservationActionInProgress(),
        const CustomerReservationActionSuccess(),
        loaded,
      ],
    );
  });

  group('reset', () {
    late Completer<PagedResult<ReservationModel>> oldSessionFetch;
    late Completer<ReservationModel> oldSessionCreate;

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'emits [Initial]',
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.reset(),
      expect: () => const [CustomerReservationInitial()],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'drops a fetchMine still in flight',
      setUp: () {
        stubFirstPages();
        oldSessionFetch = Completer();
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.upcoming,
            limit: _pageSize,
          ),
        ).thenAnswer((_) => oldSessionFetch.future);
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetchMine());
        cubit.reset();
        oldSessionFetch.complete(upcomingFirstPage);
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const [
        CustomerReservationLoading(),
        CustomerReservationInitial(),
      ],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      "an old session's fetch landing after the new session's fetch is "
      "dropped — the next user never sees the previous user's lists",
      setUp: () {
        stubFirstPages();
        oldSessionFetch = Completer();
        var upcomingCalls = 0;
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.upcoming,
            limit: _pageSize,
          ),
        ).thenAnswer((_) {
          upcomingCalls++;
          // Call 1 is the previous user's fetch — held until after the next
          // user's fetch (call 2) has completed.
          if (upcomingCalls == 1) return oldSessionFetch.future;
          return Future.value(upcomingFirstPage);
        });
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetchMine());
        cubit.reset();
        await cubit.fetchMine();
        oldSessionFetch.complete(
          PagedResult(
            items: [up2],
            meta: const PageMeta(hasMore: false, total: 1),
          ),
        );
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        const CustomerReservationLoading(),
        const CustomerReservationInitial(),
        const CustomerReservationLoading(),
        loaded,
      ],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'drops an action still in flight — no ActionSuccess, no reload',
      setUp: () {
        oldSessionCreate = Completer();
        when(
          () => repo.create(
            restaurantId: any(named: 'restaurantId'),
            scheduledAt: any(named: 'scheduledAt'),
            people: any(named: 'people'),
          ),
        ).thenAnswer((_) => oldSessionCreate.future);
      },
      build: () => CustomerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(
          cubit.create(
            restaurantId: 'rest1',
            scheduledAt: DateTime(2026, 8, 15, 19, 30),
            people: 2,
          ),
        );
        cubit.reset();
        oldSessionCreate.complete(up1);
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const [
        CustomerReservationActionInProgress(),
        CustomerReservationInitial(),
      ],
      verify: (_) => verifyNoPageFetched(),
    );
  });

  group('isClosed-guard', () {
    late Completer<ReservationModel> createCompleter;
    late Completer<PagedResult<ReservationModel>> fetchCompleter;

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'fetchMine: emits only [Loading] when closed before the fetch result arrives',
      setUp: () {
        stubFirstPages();
        fetchCompleter = Completer();
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.upcoming,
            limit: _pageSize,
          ),
        ).thenAnswer((_) => fetchCompleter.future);
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetchMine());
        await cubit.close();
        fetchCompleter.complete(upcomingFirstPage);
      },
      expect: () => const [CustomerReservationLoading()],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'create: emits only [ActionInProgress] when closed while the mutation is in flight',
      setUp: () {
        createCompleter = Completer();
        when(
          () => repo.create(
            restaurantId: 'rest1',
            scheduledAt: DateTime(2026, 8, 15, 19, 30),
            people: 2,
          ),
        ).thenAnswer((_) => createCompleter.future);
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) async {
        unawaited(
          cubit.create(
            restaurantId: 'rest1',
            scheduledAt: DateTime(2026, 8, 15, 19, 30),
            people: 2,
          ),
        );
        await cubit.close();
        createCompleter.complete(up1);
      },
      expect: () => const [CustomerReservationActionInProgress()],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'create: emits [ActionInProgress, ActionSuccess] when closed after create succeeds '
      'but before re-fetch result arrives',
      setUp: () {
        when(
          () => repo.create(
            restaurantId: 'rest1',
            scheduledAt: DateTime(2026, 8, 15, 19, 30),
            people: 2,
          ),
        ).thenAnswer((_) async => up1);
        stubFirstPages();
        fetchCompleter = Completer();
        when(
          () => repo.getMyReservationsPage(
            view: ReservationView.upcoming,
            limit: _pageSize,
          ),
        ).thenAnswer((_) => fetchCompleter.future);
      },
      build: () => CustomerReservationCubit(repo),
      act: (cubit) async {
        unawaited(
          cubit.create(
            restaurantId: 'rest1',
            scheduledAt: DateTime(2026, 8, 15, 19, 30),
            people: 2,
          ),
        );
        // yield to the event loop so create() completes and ActionSuccess is emitted
        // before the first-page re-fetch suspends on fetchCompleter
        await Future<void>.delayed(Duration.zero);
        await cubit.close();
        fetchCompleter.complete(upcomingFirstPage);
      },
      expect: () => const [
        CustomerReservationActionInProgress(),
        CustomerReservationActionSuccess(),
      ],
    );
  });

  group('failure with null code', () {
    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'fetchMine: emits [Loading, Failure] carrying null code when AppException omits code',
      setUp: () =>
          when(
            () => repo.getMyReservationsPage(
              view: any(named: 'view'),
              limit: _pageSize,
            ),
          ).thenThrow(
            const AppException(message: 'Service unavailable', statusCode: 503),
          ),
      build: () => CustomerReservationCubit(repo),
      act: (cubit) => cubit.fetchMine(),
      expect: () => const [
        CustomerReservationLoading(),
        CustomerReservationFailure('Service unavailable'),
      ],
    );

    blocTest<CustomerReservationCubit, CustomerReservationState>(
      'create: emits [ActionInProgress, ActionFailure, Initial] carrying null code when AppException omits code',
      setUp: () =>
          when(
            () => repo.create(
              restaurantId: 'rest1',
              scheduledAt: DateTime(2026, 8, 15, 19, 30),
              people: 2,
            ),
          ).thenThrow(
            const AppException(message: 'Service unavailable', statusCode: 503),
          ),
      build: () => CustomerReservationCubit(repo),
      act: (cubit) => cubit.create(
        restaurantId: 'rest1',
        scheduledAt: DateTime(2026, 8, 15, 19, 30),
        people: 2,
      ),
      // No seed — the state before the action is Initial, and it is restored.
      expect: () => const [
        CustomerReservationActionInProgress(),
        CustomerReservationActionFailure('Service unavailable'),
        CustomerReservationInitial(),
      ],
    );
  });
}

/// Builds a minimal [ReservationModel] fixture with the given [id] + [status].
ReservationModel _buildReservation(String id, ReservationStatus status) =>
    ReservationModel(
      id: id,
      restaurantId: 'rest1',
      customerId: 'c1',
      scheduledAt: DateTime(2026, 8, 15, 19, 30),
      people: 2,
      status: status,
    );
