/// Unit tests for the hand-written logic on [ReservationModel] (not generated code).
/// Type: unit.
/// Oracle: auto-resolve-stale-reservations plan D4/D10 — the owner resolve
///   window is `[scheduledAt, scheduledAt + 24h)`; the grace is written out
///   here, not read from `ReservationRules`.
/// Not yet covered: JSON (de)serialization (generated code).
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:antigravity_client/constants/constants.dart';
import 'package:antigravity_client/models/models.dart';

void main() {
  final scheduledAt = DateTime.utc(2026, 8, 1, 19);
  final reservation = ReservationModel(
    id: 'r1',
    scheduledAt: scheduledAt,
    people: 2,
    status: ReservationStatus.active,
    restaurantId: 'restaurant-1',
    customerId: 'customer-1',
  );
  const grace = Duration(hours: 24);
  const oneMs = Duration(milliseconds: 1);

  group('resolveWindowAt', () {
    test('1 ms before scheduledAt → notYet', () {
      expect(
        reservation.resolveWindowAt(scheduledAt.subtract(oneMs)),
        ResolveWindow.notYet,
      );
    });

    test('exactly at scheduledAt → open', () {
      expect(reservation.resolveWindowAt(scheduledAt), ResolveWindow.open);
    });

    test('1 ms before the 24h deadline → open', () {
      expect(
        reservation.resolveWindowAt(scheduledAt.add(grace - oneMs)),
        ResolveWindow.open,
      );
    });

    test('exactly at the 24h deadline → closed', () {
      expect(
        reservation.resolveWindowAt(scheduledAt.add(grace)),
        ResolveWindow.closed,
      );
    });
  });
}
