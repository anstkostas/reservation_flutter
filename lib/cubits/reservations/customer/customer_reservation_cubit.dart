import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import 'package:antigravity_client/constants/pagination.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/reservation_repository.dart';

part 'customer_reservation_state.dart';

/// Manages the authenticated customer's reservations as two server-filtered,
/// paginated tabs: [ReservationView.upcoming] and [ReservationView.history].
///
/// ## Mutation flow
///
/// Every mutation (create, update, cancel) emits
/// [CustomerReservationActionInProgress], then:
/// - **success** → [CustomerReservationActionSuccess] (signals widgets to show
///   feedback), then re-fetches the first page of both tabs and emits
///   [CustomerReservationLoaded] with fresh data;
/// - **failure** → [CustomerReservationActionFailure], then the state from
///   before the action.
///
/// The `Action*` states are for the sheets only. This cubit is app-level, so
/// the reservations screen behind a sheet reads the same stream — it skips
/// `Action*` states, and a failed action never replaces its list.
///
/// ## Session
///
/// [reset] (called on logout) starts a new session. A fetch or action that
/// started in an earlier session never emits — its data belongs to the
/// previous user.
///
/// ## When this pattern applies
///
/// **Dual-emit mutation feedback** — `ActionSuccess` for the snackbar, then
/// `Loaded` for the rebuild. Use only when the screen stays mounted after
/// the mutation, needs ephemeral confirmation, and needs the data to refresh.
/// If the screen navigates after the mutation (e.g. login → home), skip the
/// extra state — navigation is the feedback. See `~/.claude/my/FLUTTER.md`
/// § State Management for the rule and alternatives.
class CustomerReservationCubit extends Cubit<CustomerReservationState> {
  CustomerReservationCubit(this._repository)
    : super(const CustomerReservationInitial());

  final ReservationRepository _repository;

  /// Incremented by [reset]. A request that started before the latest reset
  /// belongs to the previous session and must not emit.
  int _session = 0;

  /// Fetches the first page of both tabs in parallel.
  ///
  /// Emits [CustomerReservationLoaded] on success,
  /// [CustomerReservationFailure] if either request fails — unless [reset]
  /// was called meanwhile (the result belongs to the previous session).
  Future<void> fetchMine() async {
    final session = _session;
    emit(const CustomerReservationLoading());
    try {
      final loaded = await _fetchFirstPages();
      if (_isStale(session)) return;
      emit(loaded);
    } on AppException catch (e) {
      if (_isStale(session)) return;
      emit(CustomerReservationFailure(e.message, code: e.code));
    }
  }

  /// Forgets the current session's lists and drops every request still in
  /// flight (a fetch or an action's reload lands without emitting).
  ///
  /// Emits [CustomerReservationInitial]. Called on logout — this cubit is
  /// app-level, so without it the previous customer's reservations would stay
  /// in memory, and a slow request could show them to the next user.
  void reset() {
    _session++;
    emit(const CustomerReservationInitial());
  }

  /// Fetches the next page of the [view] tab and appends it to that slice.
  ///
  /// Does nothing unless the state is [CustomerReservationLoaded] and the
  /// slice has more pages with no request already in flight. Never leaves
  /// [CustomerReservationLoaded]: on failure the slice keeps its items and
  /// sets `loadMoreFailed` so the UI can offer a retry (calling this again).
  Future<void> loadMore(ReservationView view) async {
    final current = state;
    if (current is! CustomerReservationLoaded) return;
    final slice = current.slice(view);
    if (slice.isLoadingMore || !slice.hasMore) return;

    // Emitted synchronously, before the await — a second trigger in the same
    // frame now sees isLoadingMore and returns at the guard above.
    final loadingSlice = slice.copyWith(
      isLoadingMore: true,
      loadMoreFailed: false,
    );
    emit(current.withSlice(view, loadingSlice));

    try {
      final page = await _repository.getMyReservationsPage(
        view: view,
        cursor: slice.nextCursor,
        limit: PageSize.reservations,
      );
      _emitLoadMoreResult(view, loadingSlice, loadingSlice.append(page));
    } on AppException {
      _emitLoadMoreResult(
        view,
        loadingSlice,
        loadingSlice.copyWith(isLoadingMore: false, loadMoreFailed: true),
      );
    }
  }

  /// Creates a reservation and re-fetches both tabs on success.
  ///
  /// See "Mutation flow" in the class docs for the emitted states.
  Future<void> create({
    required String restaurantId,
    required DateTime scheduledAt,
    required int people,
  }) {
    return _runAction(
      () => _repository.create(
        restaurantId: restaurantId,
        scheduledAt: scheduledAt,
        people: people,
      ),
    );
  }

  /// Updates the reservation with [id] and re-fetches both tabs on success.
  ///
  /// At least one of [scheduledAt] or [people] must be non-null.
  /// See "Mutation flow" in the class docs for the emitted states.
  Future<void> update({
    required String id,
    DateTime? scheduledAt,
    int? people,
  }) {
    return _runAction(
      () =>
          _repository.update(id: id, scheduledAt: scheduledAt, people: people),
    );
  }

  /// Soft-cancels the reservation with [id] and re-fetches both tabs on success.
  ///
  /// See "Mutation flow" in the class docs for the emitted states.
  Future<void> cancel(String id) {
    return _runAction(() => _repository.cancel(id));
  }

  /// Runs one mutation [action] following the "Mutation flow" in the class docs.
  ///
  /// On failure the state from before the action is re-emitted unchanged — the
  /// action never touched the list, so there is nothing to re-fetch. A failed
  /// re-fetch *after* a successful action emits [CustomerReservationFailure]:
  /// the list on screen is stale at that point, so the screen should say so.
  Future<void> _runAction(Future<void> Function() action) async {
    final session = _session;
    final previous = state;
    emit(const CustomerReservationActionInProgress());
    try {
      await action();
    } on AppException catch (e) {
      if (_isStale(session)) return;
      emit(CustomerReservationActionFailure(e.message, code: e.code));
      emit(previous);
      return;
    }
    if (_isStale(session)) return;
    emit(const CustomerReservationActionSuccess());
    try {
      final loaded = await _fetchFirstPages();
      if (_isStale(session)) return;
      emit(loaded);
    } on AppException catch (e) {
      if (_isStale(session)) return;
      emit(CustomerReservationFailure(e.message, code: e.code));
    }
  }

  /// Whether a request that started in [session] must not emit: the cubit
  /// closed, or [reset] started a new session while it was in flight.
  bool _isStale(int session) => isClosed || session != _session;

  /// Fetches the first page of both tabs in parallel.
  ///
  /// `Future.wait` rethrows the original [AppException] if either fails.
  Future<CustomerReservationLoaded> _fetchFirstPages() async {
    final pages = await Future.wait([
      _repository.getMyReservationsPage(
        view: ReservationView.upcoming,
        limit: PageSize.reservations,
      ),
      _repository.getMyReservationsPage(
        view: ReservationView.history,
        limit: PageSize.reservations,
      ),
    ]);
    return CustomerReservationLoaded(
      upcoming: PagedList.fromFirstPage(pages[0]),
      history: PagedList.fromFirstPage(pages[1]),
    );
  }

  /// Emits [updatedSlice] for [view] — unless the cubit closed or the tabs
  /// were reloaded (e.g. by a cancel) while the next page was in flight.
  ///
  /// Reload check: [loadingSlice] must still be the [view] slice in the
  /// current state. Otherwise the page belongs to the old list and appending
  /// it would mix two lists. The other slice is read from the *current* state,
  /// so a concurrent loadMore on the other tab is not overwritten.
  void _emitLoadMoreResult(
    ReservationView view,
    PagedList<ReservationModel> loadingSlice,
    PagedList<ReservationModel> updatedSlice,
  ) {
    if (isClosed) return;
    final current = state;
    if (current is! CustomerReservationLoaded) return;
    if (!identical(current.slice(view), loadingSlice)) return;
    emit(current.withSlice(view, updatedSlice));
  }
}
