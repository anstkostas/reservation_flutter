/// Page sizes sent as `limit` on every paginated list request.
///
/// The client always sends `limit` explicitly — it never relies on the
/// backend default (20). Backend maximum is 100.
abstract final class PageSize {
  /// Restaurant cards are image-heavy; 24 divides the 2/3/4-column grid evenly.
  static const int restaurants = 24;

  /// Reservation rows are light; most users never need a second page.
  static const int reservations = 50;
}

/// Limits for the owner dashboard's customer search term.
abstract final class SearchLimits {
  /// Mirrors the backend's `PAGINATION.MAX_SEARCH_LENGTH`
  /// (`reservation_backend/src/constants/pagination.ts`) — a longer `search`
  /// is rejected with 400, so the field must never accept more.
  static const int maxLength = 100;
}
