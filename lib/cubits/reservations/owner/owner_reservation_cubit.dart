import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import 'package:antigravity_client/constants/pagination.dart';
import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/reservation_repository.dart';

part 'owner_reservation_state.dart';

/// Manages reservations for the authenticated owner's restaurant as two
/// server-filtered, paginated tabs: [ReservationView.upcoming] (Active) and
/// [ReservationView.history].
///
/// The customer search term lives here (not in the state) and is applied by
/// the server to both tabs on every first-page load.
///
/// ## Load ordering
///
/// First-page loads (fetch, search change, post-resolve reload) can overlap.
/// Every load takes a new `_loadGeneration` number when it starts, and only
/// the most recently **started** load may emit — it saw the latest search term
/// and the latest server write, so an older response landing later is dropped.
/// A next page (`loadMore`) is requested with `_loadedSearch`, the term the
/// lists on screen were loaded with: a cursor belongs to the filter that
/// produced its list, not to a term whose results haven't arrived yet.
///
/// ## Mutation flow
///
/// A resolve emits [OwnerReservationActionInProgress], then:
/// - **success** → [OwnerReservationActionSuccess] (signals widgets to show
///   feedback);
/// - **failure** → [OwnerReservationActionFailure] (the dashboard shows it in a
///   SnackBar).
///
/// Either way it then re-fetches the first page of both tabs (keeping the
/// current search) and emits [OwnerReservationLoaded]. The dashboard skips the
/// `Action*` states, so its lists stay on screen throughout.
///
/// Why reload after a failure instead of re-emitting the state from before the
/// resolve (as `CustomerReservationCubit` does): the resolve cancels any
/// first-page load in flight (e.g. a search) and drops any next page that lands
/// while it runs, and a second resolve can start while the first is still in
/// flight. A saved "previous" state can therefore be stale, stuck on
/// `isLoadingMore`, or itself an `Action*` state. A reload is always correct,
/// and a failure such as "already resolved" also gets fresh data.
class OwnerReservationCubit extends Cubit<OwnerReservationState> {
  OwnerReservationCubit(this._repository)
    : super(const OwnerReservationInitial());

  final ReservationRepository _repository;

  /// Trimmed search term as typed; `null` when the search is empty.
  String? _search;

  /// The search term the lists currently on screen were loaded with —
  /// sent with `loadMore` so the next page matches its cursor.
  String? _loadedSearch;

  /// Incremented whenever a first-page load starts (or a resolve begins);
  /// a load whose number is no longer current must not emit.
  int _loadGeneration = 0;

  /// The current search term (`''` when none). The cubit is app-level and
  /// outlives the dashboard screen — the screen seeds its text field from this
  /// on mount so the field shows what the user last typed.
  String get searchTerm => _search ?? '';

  /// Fetches the first page of both tabs in parallel, filtered by the
  /// current search term.
  ///
  /// Emits [OwnerReservationLoading], then [OwnerReservationLoaded] on success
  /// or [OwnerReservationFailure] if either request fails — unless a newer
  /// first-page load started meanwhile (that one emits instead).
  Future<void> fetchOwner() async {
    emit(const OwnerReservationLoading());
    await _loadFirstPages();
  }

  /// Sets the customer search term and reloads the first page of both tabs.
  ///
  /// [term] is trimmed; an empty term clears the search. Does nothing if the
  /// term did not change. Unlike [fetchOwner] this does **not** emit
  /// [OwnerReservationLoading] — the current lists (and the search field
  /// inside them) stay on screen until the new results arrive. Emits
  /// [OwnerReservationLoaded], or [OwnerReservationFailure] on error.
  /// Dropped if a newer first-page load (another search, a resolve) started
  /// while this one was in flight.
  Future<void> setSearch(String term) async {
    final trimmed = term.trim();
    final requestedSearch = trimmed.isEmpty ? null : trimmed;
    if (requestedSearch == _search) return;
    _search = requestedSearch;
    await _loadFirstPages();
  }

  /// Fetches the next page of the [view] tab and appends it to that slice.
  ///
  /// The request uses the search term the current lists were loaded with
  /// (not a newer term still in flight) so it matches the slice's cursor.
  /// Does nothing unless the state is [OwnerReservationLoaded] and the slice
  /// has more pages with no request already in flight. Never leaves
  /// [OwnerReservationLoaded]: on failure the slice keeps its items and sets
  /// `loadMoreFailed` so the UI can offer a retry (calling this again).
  Future<void> loadMore(ReservationView view) async {
    final current = state;
    if (current is! OwnerReservationLoaded) return;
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
      final page = await _repository.getOwnerReservationsPage(
        view: view,
        search: _loadedSearch,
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

  /// Resolves the reservation with [id] to [status] (completed or no-show).
  ///
  /// Emits [OwnerReservationActionInProgress], then
  /// [OwnerReservationActionSuccess] or [OwnerReservationActionFailure], then
  /// [OwnerReservationLoaded] (both tabs re-fetched with the current search) —
  /// see "Mutation flow" in the class docs. Only a failed reload emits
  /// [OwnerReservationFailure]. Starting a resolve invalidates any first-page
  /// load already in flight (its data predates this write). The reload itself
  /// is dropped if a newer load (a search change) starts before it completes —
  /// that one emits instead.
  Future<void> resolve({
    required String id,
    required ReservationStatus status,
  }) async {
    emit(const OwnerReservationActionInProgress());
    _loadGeneration++;
    try {
      await _repository.resolve(id: id, status: status);
      if (isClosed) return;
      emit(const OwnerReservationActionSuccess());
    } on AppException catch (e) {
      if (isClosed) return;
      emit(OwnerReservationActionFailure(e.message, code: e.code));
    }
    await _loadFirstPages();
  }

  /// Forgets everything from the current session: the search term, the lists,
  /// and any first-page load still in flight (it is dropped when it lands).
  ///
  /// Emits [OwnerReservationInitial]. Called on logout — this cubit is
  /// app-level, so without it the next owner to log in would inherit the
  /// previous owner's search term.
  void reset() {
    _search = null;
    _loadedSearch = null;
    _loadGeneration++;
    emit(const OwnerReservationInitial());
  }

  /// Fetches the first page of both tabs for the current search term and
  /// emits the result — only if no newer first-page load (or resolve) started
  /// meanwhile. The single place that records [_loadedSearch].
  Future<void> _loadFirstPages() async {
    final generation = ++_loadGeneration;
    final search = _search;
    try {
      final loaded = await _fetchFirstPages(search);
      if (isClosed || generation != _loadGeneration) return;
      _loadedSearch = search;
      emit(loaded);
    } on AppException catch (e) {
      if (isClosed || generation != _loadGeneration) return;
      emit(OwnerReservationFailure(e.message, code: e.code));
    }
  }

  /// Fetches the first page of both tabs in parallel for [search].
  ///
  /// `Future.wait` rethrows the original [AppException] if either fails.
  Future<OwnerReservationLoaded> _fetchFirstPages(String? search) async {
    final pages = await Future.wait([
      _repository.getOwnerReservationsPage(
        view: ReservationView.upcoming,
        search: search,
        limit: PageSize.reservations,
      ),
      _repository.getOwnerReservationsPage(
        view: ReservationView.history,
        search: search,
        limit: PageSize.reservations,
      ),
    ]);
    return OwnerReservationLoaded(
      upcoming: PagedList.fromFirstPage(pages[0]),
      history: PagedList.fromFirstPage(pages[1]),
    );
  }

  /// Emits [updatedSlice] for [view] — unless the cubit closed or the tabs
  /// were reloaded (resolve, search change) while the next page was in flight.
  ///
  /// Reload check: [loadingSlice] must still be the [view] slice in the
  /// current state. Otherwise the page belongs to the old list (e.g. the old
  /// search term) and appending it would mix two lists. The other slice is
  /// read from the *current* state, so a concurrent loadMore on the other tab
  /// is not overwritten.
  void _emitLoadMoreResult(
    ReservationView view,
    PagedList<ReservationModel> loadingSlice,
    PagedList<ReservationModel> updatedSlice,
  ) {
    if (isClosed) return;
    final current = state;
    if (current is! OwnerReservationLoaded) return;
    if (!identical(current.slice(view), loadingSlice)) return;
    emit(current.withSlice(view, updatedSlice));
  }
}
