part of 'owner_reservation_cubit.dart';

/// All states [OwnerReservationCubit] can emit.
sealed class OwnerReservationState extends Equatable {
  const OwnerReservationState();
}

/// No fetch has been requested yet.
final class OwnerReservationInitial extends OwnerReservationState {
  const OwnerReservationInitial();

  @override
  List<Object?> get props => [];
}

/// A first-page fetch is in flight (resolve uses
/// [OwnerReservationActionInProgress] instead).
final class OwnerReservationLoading extends OwnerReservationState {
  const OwnerReservationLoading();

  @override
  List<Object?> get props => [];
}

/// The first page of both tabs was fetched successfully.
///
/// Each tab is its own server-filtered (and server-searched) [PagedList].
/// Loading further pages stays in this state — the slice carries the
/// `isLoadingMore` / `loadMoreFailed` flags.
final class OwnerReservationLoaded extends OwnerReservationState {
  const OwnerReservationLoaded({required this.upcoming, required this.history});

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
  OwnerReservationLoaded withSlice(
    ReservationView view,
    PagedList<ReservationModel> slice,
  ) {
    return switch (view) {
      ReservationView.upcoming => OwnerReservationLoaded(
        upcoming: slice,
        history: history,
      ),
      ReservationView.history => OwnerReservationLoaded(
        upcoming: upcoming,
        history: slice,
      ),
    };
  }

  @override
  List<Object?> get props => [upcoming, history];
}

/// A resolve mutation (completed or no-show) is in flight.
///
/// Separate from [OwnerReservationLoading] so the dashboard keeps its lists
/// (and search field) on screen while the resolve runs.
final class OwnerReservationActionInProgress extends OwnerReservationState {
  const OwnerReservationActionInProgress();

  @override
  List<Object?> get props => [];
}

/// A resolve mutation failed.
///
/// Separate from [OwnerReservationFailure] so the dashboard never swaps its
/// lists for an error view because a resolve failed — it shows a SnackBar.
/// The cubit then reloads both tabs. [message] / [code] follow the same
/// contract as [OwnerReservationFailure].
final class OwnerReservationActionFailure extends OwnerReservationState {
  const OwnerReservationActionFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  List<Object?> get props => [message, code];
}

/// A resolve mutation (completed or no-show) completed successfully.
///
/// Emitted immediately before the cubit re-fetches and emits
/// [OwnerReservationLoaded] with fresh data. Widgets can listen for this
/// state to show a brief success indicator.
final class OwnerReservationActionSuccess extends OwnerReservationState {
  const OwnerReservationActionSuccess();

  @override
  List<Object?> get props => [];
}

/// Fetching the first pages failed (resolve uses
/// [OwnerReservationActionFailure] instead).
///
/// [message] is from the backend error response and is safe to display to the user.
/// [code] is the machine-readable error code — use it to look up a localized string.
final class OwnerReservationFailure extends OwnerReservationState {
  const OwnerReservationFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  List<Object?> get props => [message, code];
}
