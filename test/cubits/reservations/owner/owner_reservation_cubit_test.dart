/// Unit tests for OwnerReservationCubit.
/// Type: unit (repository mocked with mocktail).
/// Oracle: cursor-pagination plan §Phase 3 (3.3 cubit rules, 3.6 cases) +
///   §API contract — page size 50; first pages of both views via one
///   Loaded(upcoming, history); setSearch reloads both slices with the term;
///   resolve emits ActionInProgress → ActionSuccess → Loaded and reloads both
///   slices with the current search (BRAIN_INDEX dual-emit gotcha); a failed
///   resolve emits ActionInProgress → ActionFailure → Loaded, reloading both
///   slices too (TODO.md issue "failed owner resolve blanks the dashboard", decided
///   2026-12-03: reload, don't restore the previous state); search is trimmed
///   and empty → no search; loadMore guards + failure flag (never Failure).
///   setSearch emitting no Loading and dropping out-of-order responses come
///   from its dartdoc. Load ordering (Phase 3 review S1–S3): only the most
///   recently started first-page load may emit; a resolve invalidates loads
///   in flight; loadMore sends the term the current lists were loaded with.
/// Covers: fetchOwner success / failure (with + null code); setSearch (term
///   forwarded to both views, trimmed, cleared, unchanged-term no-op, stale
///   response dropped, searchTerm getter); resolve success (dual-emit, current
///   search kept) + failure (both tabs reloaded); reset (Initial, searchTerm
///   cleared, next fetch unfiltered, in-flight load dropped; from the issue
///   "owner search term survives logout" (TODO.md)); loadMore (search + cursor
///   forwarded, guards, failure flag); load ordering (loadMore page dropped
///   on a setSearch reload, loadMore during setSearch uses the loaded term,
///   stale resolve reload dropped, setSearch during resolve dropped, failed
///   resolve ends on the in-flight search's lists, failed resolve during a
///   loadMore ends on a fresh slice);
///   isClosed-guard: fetchOwner pre-Loaded,
///   resolve pre-ActionSuccess, resolve pre-Loaded.
/// Not yet covered: catch-block isClosed guard (on AppException catch — closing cubit
///   between throw and catch is not realistically testable with blocTest).
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/cubits/reservations/owner/owner_reservation_cubit.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/reservation_repository.dart';

class MockReservationRepository extends Mock implements ReservationRepository {}

/// Plan §Key decisions: reservations are requested 50 per page.
const _pageSize = 50;

void main() {
  late MockReservationRepository repo;

  setUpAll(() {
    registerFallbackValue(ReservationStatus.completed);
    registerFallbackValue(ReservationView.upcoming);
  });

  setUp(() => repo = MockReservationRepository());

  final up1 = _buildReservation('up1', ReservationStatus.active);
  final up2 = _buildReservation('up2', ReservationStatus.active);
  final hi1 = _buildReservation('hi1', ReservationStatus.completed);
  final maria = _buildReservation('maria1', ReservationStatus.active);

  PagedResult<ReservationModel> page(
    List<ReservationModel> items, {
    String? nextCursor,
  }) => PagedResult(
    items: items,
    meta: PageMeta(
      nextCursor: nextCursor,
      hasMore: nextCursor != null,
      total: items.length + (nextCursor != null ? 1 : 0),
    ),
  );

  PagedList<ReservationModel> list(
    List<ReservationModel> items, {
    String? nextCursor,
  }) => PagedList.fromFirstPage(page(items, nextCursor: nextCursor));

  // Unfiltered first pages: upcoming has more, history is complete.
  final loaded = OwnerReservationLoaded(
    upcoming: list([up1], nextCursor: 'u-c1'),
    history: list([hi1]),
  );
  // First pages for the search term 'maria'.
  final loadedMaria = OwnerReservationLoaded(
    upcoming: list([maria]),
    history: list([]),
  );

  /// Stubs the first page of both views for [search] with the given items.
  void stubFirstPages({
    String? search,
    required List<ReservationModel> upcoming,
    String? upcomingCursor,
    required List<ReservationModel> history,
  }) {
    when(
      () => repo.getOwnerReservationsPage(
        view: ReservationView.upcoming,
        search: search,
        limit: _pageSize,
      ),
    ).thenAnswer((_) async => page(upcoming, nextCursor: upcomingCursor));
    when(
      () => repo.getOwnerReservationsPage(
        view: ReservationView.history,
        search: search,
        limit: _pageSize,
      ),
    ).thenAnswer((_) async => page(history));
  }

  void stubUnfiltered() =>
      stubFirstPages(upcoming: [up1], upcomingCursor: 'u-c1', history: [hi1]);

  void stubMaria() =>
      stubFirstPages(search: 'maria', upcoming: [maria], history: []);

  void verifyBothViewsFetched({String? search}) {
    for (final view in ReservationView.values) {
      verify(
        () => repo.getOwnerReservationsPage(
          view: view,
          search: search,
          limit: _pageSize,
        ),
      ).called(1);
    }
  }

  void verifyNoPageFetched() {
    verifyNever(
      () => repo.getOwnerReservationsPage(
        view: any(named: 'view'),
        search: any(named: 'search'),
        cursor: any(named: 'cursor'),
        limit: any(named: 'limit'),
      ),
    );
  }

  group('fetchOwner', () {
    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'emits [Loading, Loaded] with the first page of both tabs, no search',
      setUp: stubUnfiltered,
      build: () => OwnerReservationCubit(repo),
      act: (cubit) => cubit.fetchOwner(),
      expect: () => [const OwnerReservationLoading(), loaded],
      verify: (_) => verifyBothViewsFetched(),
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'emits [Loading, Failure] carrying message and code when a fetch throws',
      setUp: () =>
          when(
            () => repo.getOwnerReservationsPage(
              view: any(named: 'view'),
              limit: _pageSize,
            ),
          ).thenThrow(
            const AppException(
              message: 'Server error',
              statusCode: 500,
              code: 'INTERNAL',
            ),
          ),
      build: () => OwnerReservationCubit(repo),
      act: (cubit) => cubit.fetchOwner(),
      expect: () => const [
        OwnerReservationLoading(),
        OwnerReservationFailure('Server error', code: 'INTERNAL'),
      ],
    );
  });

  group('setSearch', () {
    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'reloads both tabs with the term — no Loading, the list stays on screen',
      setUp: stubMaria,
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.setSearch('maria'),
      expect: () => [loadedMaria],
      verify: (cubit) {
        verifyBothViewsFetched(search: 'maria');
        expect(cubit.searchTerm, 'maria');
      },
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'trims the term before sending it',
      setUp: stubMaria,
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.setSearch('  maria  '),
      expect: () => [loadedMaria],
      verify: (_) => verifyBothViewsFetched(search: 'maria'),
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'an empty / whitespace term clears the search (no `search` sent)',
      setUp: () {
        stubMaria();
        stubUnfiltered();
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        await cubit.setSearch('maria');
        await cubit.setSearch('   ');
      },
      expect: () => [loadedMaria, loaded],
      verify: (cubit) {
        verifyBothViewsFetched(search: 'maria');
        verifyBothViewsFetched();
        expect(cubit.searchTerm, '');
      },
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'an unchanged term sends no request',
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.setSearch(''),
      expect: () => const <OwnerReservationState>[],
      verify: (_) => verifyNoPageFetched(),
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'emits Failure when the search request fails',
      setUp: () =>
          when(
            () => repo.getOwnerReservationsPage(
              view: any(named: 'view'),
              search: 'maria',
              limit: _pageSize,
            ),
          ).thenThrow(
            const AppException(message: 'boom', statusCode: 500, code: 'X'),
          ),
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.setSearch('maria'),
      expect: () => const [OwnerReservationFailure('boom', code: 'X')],
    );
  });

  group('setSearch stale response', () {
    late Completer<PagedResult<ReservationModel>> oldTermCompleter;

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'drops the response of a term that was replaced while in flight',
      setUp: () {
        oldTermCompleter = Completer();
        when(
          () => repo.getOwnerReservationsPage(
            view: any(named: 'view'),
            search: 'mar',
            limit: _pageSize,
          ),
        ).thenAnswer((_) => oldTermCompleter.future);
        stubMaria();
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.setSearch('mar'));
        await cubit.setSearch('maria');
        oldTermCompleter.complete(page([up1, up2]));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [loadedMaria],
    );
  });

  group('resolve', () {
    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'emits [ActionInProgress, ActionSuccess, Loaded] with fresh first pages',
      setUp: () {
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenAnswer((_) async => up1);
        stubUnfiltered();
      },
      build: () => OwnerReservationCubit(repo),
      act: (cubit) =>
          cubit.resolve(id: 'up1', status: ReservationStatus.completed),
      expect: () => [
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionSuccess(),
        loaded,
      ],
      verify: (_) {
        verify(
          () => repo.resolve(id: 'up1', status: ReservationStatus.completed),
        ).called(1);
        verifyBothViewsFetched();
      },
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'keeps the current search term when reloading after the resolve',
      setUp: () {
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenAnswer((_) async => maria);
        stubMaria();
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        await cubit.setSearch('maria');
        await cubit.resolve(id: 'maria1', status: ReservationStatus.noShow);
      },
      expect: () => [
        loadedMaria,
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionSuccess(),
        loadedMaria,
      ],
      verify: (_) {
        // once for setSearch, once for the post-resolve reload
        for (final view in ReservationView.values) {
          verify(
            () => repo.getOwnerReservationsPage(
              view: view,
              search: 'maria',
              limit: _pageSize,
            ),
          ).called(2);
        }
      },
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'emits [ActionInProgress, ActionFailure, Loaded] — never the whole-page '
      'Failure — and reloads both tabs when the resolve throws',
      setUp: () {
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenThrow(
          const AppException(
            message: 'Not allowed',
            statusCode: 403,
            code: 'FORBIDDEN',
          ),
        );
        stubUnfiltered();
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) =>
          cubit.resolve(id: 'up1', status: ReservationStatus.noShow),
      expect: () => [
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionFailure('Not allowed', code: 'FORBIDDEN'),
        loaded,
      ],
      verify: (_) => verifyBothViewsFetched(),
    );
  });

  group('reset', () {
    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'emits [Initial] and clears the search term',
      setUp: stubMaria,
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        await cubit.setSearch('maria');
        cubit.reset();
      },
      expect: () => [loadedMaria, const OwnerReservationInitial()],
      verify: (cubit) => expect(cubit.searchTerm, ''),
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'the next fetchOwner after a reset loads with no search',
      setUp: () {
        stubMaria();
        stubUnfiltered();
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        await cubit.setSearch('maria');
        cubit.reset();
        await cubit.fetchOwner();
      },
      expect: () => [
        loadedMaria,
        const OwnerReservationInitial(),
        const OwnerReservationLoading(),
        loaded,
      ],
      verify: (_) => verifyBothViewsFetched(),
    );

    late Completer<PagedResult<ReservationModel>> pendingSearch;

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'drops a first-page load still in flight',
      setUp: () {
        pendingSearch = Completer();
        stubMaria();
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            search: 'maria',
            limit: _pageSize,
          ),
        ).thenAnswer((_) => pendingSearch.future);
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.setSearch('maria'));
        cubit.reset();
        pendingSearch.complete(page([maria]));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const [OwnerReservationInitial()],
    );
  });

  group('loadMore', () {
    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'appends the next upcoming page, sending the cursor and current search',
      setUp: () {
        stubFirstPages(
          search: 'maria',
          upcoming: [maria],
          upcomingCursor: 'u-c1',
          history: [],
        );
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            search: 'maria',
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        ).thenAnswer((_) async => page([up2]));
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        await cubit.setSearch('maria');
        await cubit.loadMore(ReservationView.upcoming);
      },
      skip: 1, // the setSearch Loaded
      expect: () {
        final firstUpcoming = list([maria], nextCursor: 'u-c1');
        return [
          OwnerReservationLoaded(
            upcoming: firstUpcoming.copyWith(isLoadingMore: true),
            history: list([]),
          ),
          OwnerReservationLoaded(
            upcoming: PagedList<ReservationModel>(
              items: [maria, up2],
              hasMore: false,
              total: 1,
            ),
            history: list([]),
          ),
        ];
      },
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'is ignored while that tab is already loading',
      build: () => OwnerReservationCubit(repo),
      seed: () => OwnerReservationLoaded(
        upcoming: loaded.upcoming.copyWith(isLoadingMore: true),
        history: loaded.history,
      ),
      act: (cubit) => cubit.loadMore(ReservationView.upcoming),
      expect: () => const <OwnerReservationState>[],
      verify: (_) => verifyNoPageFetched(),
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'is ignored when that tab has no more pages',
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.loadMore(ReservationView.history),
      expect: () => const <OwnerReservationState>[],
      verify: (_) => verifyNoPageFetched(),
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'on failure keeps the items and sets loadMoreFailed — never Failure',
      setUp: () => when(
        () => repo.getOwnerReservationsPage(
          view: ReservationView.upcoming,
          cursor: 'u-c1',
          limit: _pageSize,
        ),
      ).thenThrow(const AppException(message: 'boom', statusCode: 500)),
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) => cubit.loadMore(ReservationView.upcoming),
      expect: () => [
        OwnerReservationLoaded(
          upcoming: loaded.upcoming.copyWith(isLoadingMore: true),
          history: loaded.history,
        ),
        OwnerReservationLoaded(
          upcoming: loaded.upcoming.copyWith(loadMoreFailed: true),
          history: loaded.history,
        ),
      ],
    );
  });

  // Review rules: only the most recently STARTED first-page load may emit;
  // a resolve invalidates loads already in flight; loadMore uses the term
  // the lists on screen were loaded with (a cursor belongs to its filter).
  group('load ordering', () {
    late Completer<PagedResult<ReservationModel>> pending;

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'loadMore page is dropped when a setSearch reload lands while it is in flight',
      setUp: () {
        pending = Completer();
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        ).thenAnswer((_) => pending.future);
        stubMaria();
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.loadMore(ReservationView.upcoming));
        await cubit.setSearch('maria');
        pending.complete(page([up2]));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        OwnerReservationLoaded(
          upcoming: loaded.upcoming.copyWith(isLoadingMore: true),
          history: loaded.history,
        ),
        loadedMaria,
      ],
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'loadMore started while a setSearch is in flight sends the term the '
      'lists were loaded with (none), not the new term',
      setUp: () {
        pending = Completer();
        for (final view in ReservationView.values) {
          when(
            () => repo.getOwnerReservationsPage(
              view: view,
              search: 'maria',
              limit: _pageSize,
            ),
          ).thenAnswer((_) => pending.future);
        }
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        ).thenAnswer((_) async => page([up2]));
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.setSearch('maria'));
        await cubit.loadMore(ReservationView.upcoming);
        pending.complete(page([maria]));
        await Future<void>.delayed(Duration.zero);
      },
      verify: (_) {
        // search omitted = null: the term the seeded lists were loaded with.
        verify(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        ).called(1);
        verifyNever(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            search: 'maria',
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        );
      },
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'a resolve reload started with the old term is dropped when a '
      'setSearch starts and completes after it',
      setUp: () {
        pending = Completer();
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenAnswer((_) async => up1);
        // resolve's reload (no search) — held on the upcoming view.
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            limit: _pageSize,
          ),
        ).thenAnswer((_) => pending.future);
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.history,
            limit: _pageSize,
          ),
        ).thenAnswer((_) async => page([hi1]));
        stubMaria();
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(
          cubit.resolve(id: 'up1', status: ReservationStatus.completed),
        );
        // let the resolve call finish so its reload is suspended on `pending`
        await Future<void>.delayed(Duration.zero);
        await cubit.setSearch('maria');
        pending.complete(page([up1], nextCursor: 'u-c1'));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionSuccess(),
        loadedMaria,
      ],
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'a setSearch in flight when resolve starts is dropped — the resolve '
      'reload is the final Loaded',
      setUp: () {
        pending = Completer();
        var mariaCalls = 0;
        for (final view in ReservationView.values) {
          when(
            () => repo.getOwnerReservationsPage(
              view: view,
              search: 'maria',
              limit: _pageSize,
            ),
          ).thenAnswer((_) {
            mariaCalls++;
            // Calls 1–2 are setSearch's (one per view) — held until after
            // the resolve; calls 3–4 are the resolve reload.
            if (mariaCalls <= 2) return pending.future;
            return Future.value(
              view == ReservationView.upcoming ? page([maria]) : page([]),
            );
          });
        }
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenAnswer((_) async => maria);
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.setSearch('maria'));
        await cubit.resolve(id: 'maria1', status: ReservationStatus.noShow);
        pending.complete(page([up1, up2]));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionSuccess(),
        loadedMaria,
      ],
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'a setSearch in flight when a resolve fails is not lost — the failure '
      "reload ends on the search's lists",
      setUp: () {
        pending = Completer();
        var mariaCalls = 0;
        for (final view in ReservationView.values) {
          when(
            () => repo.getOwnerReservationsPage(
              view: view,
              search: 'maria',
              limit: _pageSize,
            ),
          ).thenAnswer((_) {
            mariaCalls++;
            // Calls 1–2 are setSearch's (dropped by the resolve) — held until
            // after it; calls 3–4 are the failure reload.
            if (mariaCalls <= 2) return pending.future;
            return Future.value(
              view == ReservationView.upcoming ? page([maria]) : page([]),
            );
          });
        }
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenThrow(
          const AppException(message: 'Already resolved', statusCode: 400),
        );
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.setSearch('maria'));
        await cubit.resolve(id: 'up1', status: ReservationStatus.noShow);
        pending.complete(page([up1, up2]));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionFailure('Already resolved'),
        loadedMaria,
      ],
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'a loadMore in flight when a resolve fails is dropped — the tab ends on '
      'a fresh first page, not stuck on isLoadingMore',
      setUp: () {
        pending = Completer();
        stubUnfiltered();
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            cursor: 'u-c1',
            limit: _pageSize,
          ),
        ).thenAnswer((_) => pending.future);
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenThrow(
          const AppException(message: 'Already resolved', statusCode: 400),
        );
      },
      build: () => OwnerReservationCubit(repo),
      seed: () => loaded,
      act: (cubit) async {
        unawaited(cubit.loadMore(ReservationView.upcoming));
        await cubit.resolve(id: 'up1', status: ReservationStatus.noShow);
        pending.complete(page([up2]));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        OwnerReservationLoaded(
          upcoming: loaded.upcoming.copyWith(isLoadingMore: true),
          history: loaded.history,
        ),
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionFailure('Already resolved'),
        // isLoadingMore false again; the late next page is not appended.
        loaded,
      ],
    );
  });

  group('isClosed-guard', () {
    late Completer<ReservationModel> resolveCompleter;
    late Completer<PagedResult<ReservationModel>> fetchCompleter;

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'fetchOwner: emits only [Loading] when closed before the fetch result arrives',
      setUp: () {
        stubUnfiltered();
        fetchCompleter = Completer();
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            limit: _pageSize,
          ),
        ).thenAnswer((_) => fetchCompleter.future);
      },
      build: () => OwnerReservationCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetchOwner());
        await cubit.close();
        fetchCompleter.complete(page([up1]));
      },
      expect: () => const [OwnerReservationLoading()],
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'resolve: emits only [ActionInProgress] when closed while the mutation '
      'is in flight',
      setUp: () {
        resolveCompleter = Completer();
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenAnswer((_) => resolveCompleter.future);
      },
      build: () => OwnerReservationCubit(repo),
      act: (cubit) async {
        unawaited(
          cubit.resolve(id: 'up1', status: ReservationStatus.completed),
        );
        await cubit.close();
        resolveCompleter.complete(up1);
      },
      expect: () => const [OwnerReservationActionInProgress()],
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'resolve: emits [ActionInProgress, ActionSuccess] when closed after '
      'resolve succeeds but before re-fetch result arrives',
      setUp: () {
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenAnswer((_) async => up1);
        stubUnfiltered();
        fetchCompleter = Completer();
        when(
          () => repo.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            limit: _pageSize,
          ),
        ).thenAnswer((_) => fetchCompleter.future);
      },
      build: () => OwnerReservationCubit(repo),
      act: (cubit) async {
        unawaited(
          cubit.resolve(id: 'up1', status: ReservationStatus.completed),
        );
        // yield to the event loop so resolve() completes and ActionSuccess is emitted
        // before the first-page re-fetch suspends on fetchCompleter
        await Future<void>.delayed(Duration.zero);
        await cubit.close();
        fetchCompleter.complete(page([up1]));
      },
      expect: () => const [
        OwnerReservationActionInProgress(),
        OwnerReservationActionSuccess(),
      ],
    );
  });

  group('failure with null code', () {
    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'fetchOwner: emits [Loading, Failure] carrying null code when AppException omits code',
      setUp: () =>
          when(
            () => repo.getOwnerReservationsPage(
              view: any(named: 'view'),
              limit: _pageSize,
            ),
          ).thenThrow(
            const AppException(message: 'Service unavailable', statusCode: 503),
          ),
      build: () => OwnerReservationCubit(repo),
      act: (cubit) => cubit.fetchOwner(),
      expect: () => const [
        OwnerReservationLoading(),
        OwnerReservationFailure('Service unavailable'),
      ],
    );

    blocTest<OwnerReservationCubit, OwnerReservationState>(
      'resolve: emits ActionFailure carrying null code when AppException '
      'omits code',
      setUp: () {
        when(
          () => repo.resolve(
            id: any(named: 'id'),
            status: any(named: 'status'),
          ),
        ).thenThrow(
          const AppException(message: 'Service unavailable', statusCode: 503),
        );
        stubUnfiltered();
      },
      build: () => OwnerReservationCubit(repo),
      act: (cubit) =>
          cubit.resolve(id: 'up1', status: ReservationStatus.noShow),
      expect: () => [
        const OwnerReservationActionInProgress(),
        const OwnerReservationActionFailure('Service unavailable'),
        loaded,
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
      scheduledAt: DateTime(2026, 1, 1, 19),
      people: 2,
      status: status,
    );
