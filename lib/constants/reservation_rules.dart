/// Reservation business rules the client checks before sending a request.
///
/// The backend stays the source of truth — these only let the form reject
/// an invalid value with a specific message instead of a generic server error.
abstract final class ReservationRules {
  /// Minimum lead time between now and `scheduledAt`.
  ///
  /// Mirrors the backend's 30-minute check in `validateReservationDateTime`
  /// (`reservation_backend/src/utils/dateTimeUtils.ts`) and React's
  /// `RESERVATION_MIN_BUFFER_MINUTES`.
  static const int minLeadMinutes = 30;
}
