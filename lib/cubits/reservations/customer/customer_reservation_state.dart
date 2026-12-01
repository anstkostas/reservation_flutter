part of 'customer_reservation_cubit.dart';

/// All states [CustomerReservationCubit] can emit.
sealed class CustomerReservationState extends Equatable {
  const CustomerReservationState();
}

/// No fetch has been requested yet.
final class CustomerReservationInitial extends CustomerReservationState {
  const CustomerReservationInitial();

  @override
  List<Object?> get props => [];
}

/// The first pages are being fetched (mutations use
/// [CustomerReservationActionInProgress] instead).
final class CustomerReservationLoading extends CustomerReservationState {
  const CustomerReservationLoading();

  @override
  List<Object?> get props => [];
}

/// The first page of both tabs was fetched successfully.
///
/// Each tab is its own server-filtered [PagedList]. Loading further pages
/// stays in this state — the slice carries the `isLoadingMore` /
/// `loadMoreFailed` flags.
final class CustomerReservationLoaded extends CustomerReservationState {
  const CustomerReservationLoaded({
    required this.upcoming,
    required this.history,
  });

  /// Active reservations (incl. past unresolved ones), soonest first.
  final PagedList<ReservationModel> upcoming;

  /// Canceled / completed / no-show reservations, newest first.
  final PagedList<ReservationModel> history;

  /// The slice backing the [view] tab.
  PagedList<ReservationModel> slice(ReservationView view) {
    return switch (view) {
      ReservationView.upcoming => upcoming,
      ReservationView.history => history,
    };
  }

  /// A copy with the [view] tab's slice replaced by [slice]; the other
  /// slice is kept as the same instance.
  CustomerReservationLoaded withSlice(
    ReservationView view,
    PagedList<ReservationModel> slice,
  ) {
    return switch (view) {
      ReservationView.upcoming => CustomerReservationLoaded(
        upcoming: slice,
        history: history,
      ),
      ReservationView.history => CustomerReservationLoaded(
        upcoming: upcoming,
        history: slice,
      ),
    };
  }

  @override
  List<Object?> get props => [upcoming, history];
}

/// A create, update, or cancel mutation is in flight.
///
/// Separate from [CustomerReservationLoading] so the reservations screen keeps
/// its list while a sheet submits — only the sheets react to this state.
final class CustomerReservationActionInProgress
    extends CustomerReservationState {
  const CustomerReservationActionInProgress();

  @override
  List<Object?> get props => [];
}

/// A create, update, or cancel mutation failed.
///
/// Separate from [CustomerReservationFailure] so the reservations screen never
/// swaps its list for an error view because a sheet's action failed. The cubit
/// emits the state from before the action right after this one.
/// [message] / [code] follow the same contract as [CustomerReservationFailure].
final class CustomerReservationActionFailure extends CustomerReservationState {
  const CustomerReservationActionFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  List<Object?> get props => [message, code];
}

/// A create, update, or cancel mutation completed successfully.
///
/// Emitted immediately before the cubit re-fetches and emits
/// [CustomerReservationLoaded] with fresh data. Widgets can listen for this
/// state to show a brief success indicator.
final class CustomerReservationActionSuccess extends CustomerReservationState {
  const CustomerReservationActionSuccess();

  @override
  List<Object?> get props => [];
}

/// Fetching the first pages failed (mutations use
/// [CustomerReservationActionFailure] instead).
///
/// [message] is from the backend error response and is safe to display to the user.
/// [code] is the machine-readable error code — use it to look up a localized string.
final class CustomerReservationFailure extends CustomerReservationState {
  const CustomerReservationFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  List<Object?> get props => [message, code];
}
