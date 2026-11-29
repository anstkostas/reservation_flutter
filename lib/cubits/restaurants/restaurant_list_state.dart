part of 'restaurant_list_cubit.dart';

/// All states [RestaurantListCubit] can emit.
sealed class RestaurantListState extends Equatable {
  const RestaurantListState();
}

/// No fetch has been requested yet.
final class RestaurantListInitial extends RestaurantListState {
  const RestaurantListInitial();

  @override
  List<Object?> get props => [];
}

/// The first page is in-flight.
final class RestaurantListLoading extends RestaurantListState {
  const RestaurantListLoading();

  @override
  List<Object?> get props => [];
}

/// At least the first page was fetched successfully.
///
/// Loading further pages stays in this state — [restaurants] carries the
/// `isLoadingMore` / `loadMoreFailed` flags.
final class RestaurantListLoaded extends RestaurantListState {
  const RestaurantListLoaded(this.restaurants);

  final PagedList<RestaurantModel> restaurants;

  @override
  List<Object?> get props => [restaurants];
}

/// The fetch failed.
///
/// [message] is from the backend error response and is safe to display to the user.
/// [code] is the machine-readable error code — use it to look up a localized string.
final class RestaurantListFailure extends RestaurantListState {
  const RestaurantListFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  List<Object?> get props => [message, code];
}
