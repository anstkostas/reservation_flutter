import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import 'package:antigravity_client/constants/pagination.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';

part 'restaurant_list_state.dart';

/// Fetches and holds the restaurant list, one page at a time.
///
/// App-level — created in `app.dart`, so the loaded pages survive navigation.
/// The server sorts by name; the cubit only appends pages in the order received.
class RestaurantListCubit extends Cubit<RestaurantListState> {
  RestaurantListCubit(this._repository) : super(const RestaurantListInitial());

  final RestaurantRepository _repository;

  /// Fetches the first page of restaurants, replacing anything loaded before.
  ///
  /// Emits [RestaurantListLoading], then [RestaurantListLoaded] on success or
  /// [RestaurantListFailure] if the request fails.
  Future<void> fetchFirstPage() async {
    emit(const RestaurantListLoading());
    try {
      final page = await _repository.getPage(limit: PageSize.restaurants);
      if (isClosed) return;
      emit(RestaurantListLoaded(PagedList.fromFirstPage(page)));
    } on AppException catch (e) {
      if (isClosed) return;
      emit(RestaurantListFailure(e.message, code: e.code));
    }
  }

  /// Fetches the next page and appends it to the loaded restaurants.
  ///
  /// Does nothing unless the state is [RestaurantListLoaded] with more pages
  /// available and no next-page request already in flight. Never leaves
  /// [RestaurantListLoaded]: on failure the loaded items are kept and
  /// `loadMoreFailed` is set so the UI can offer a retry (calling this again).
  Future<void> loadMore() async {
    final current = state;
    if (current is! RestaurantListLoaded) return;
    final list = current.restaurants;
    if (list.isLoadingMore || !list.hasMore) return;

    // Emitted synchronously, before the await — a second trigger in the same
    // frame now sees isLoadingMore and returns at the guard above.
    final loadingList = list.copyWith(
      isLoadingMore: true,
      loadMoreFailed: false,
    );
    emit(RestaurantListLoaded(loadingList));

    try {
      final page = await _repository.getPage(
        cursor: list.nextCursor,
        limit: PageSize.restaurants,
      );
      if (isClosed || !_isStillShowing(loadingList)) return;
      emit(RestaurantListLoaded(loadingList.append(page)));
    } on AppException {
      if (isClosed || !_isStillShowing(loadingList)) return;
      emit(
        RestaurantListLoaded(
          loadingList.copyWith(isLoadingMore: false, loadMoreFailed: true),
        ),
      );
    }
  }

  /// Whether [loadingList] is still the list in the current state.
  ///
  /// False when the list was reloaded while the next page was in flight
  /// (e.g. a locale change) — appending that page would mix two lists.
  bool _isStillShowing(PagedList<RestaurantModel> loadingList) {
    final current = state;
    return current is RestaurantListLoaded &&
        identical(current.restaurants, loadingList);
  }
}
