/// Where "now" falls relative to a reservation's owner resolve window
/// `[scheduledAt, scheduledAt + ReservationRules.resolveGraceHours)`.
///
/// - [notYet] — before `scheduledAt`: the guest hasn't arrived yet.
/// - [open] — the owner may mark the reservation completed / no-show.
/// - [closed] — the grace period is over; the server auto-completes it.
enum ResolveWindow { notYet, open, closed }
