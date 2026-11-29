/// The reservation list tab requested from the server via the `view` query param.
///
/// - [upcoming] — `status = active`, soonest first. Includes **past** active
///   reservations the owner has not resolved yet.
/// - [history] — every non-active status, newest first.
///
/// The backend also accepts `all` (backward compatibility for old clients);
/// this client never requests it.
enum ReservationView {
  upcoming,
  history;

  /// The value sent as the `view` query parameter.
  String get apiValue {
    return switch (this) {
      ReservationView.upcoming => 'upcoming',
      ReservationView.history => 'history',
    };
  }
}
