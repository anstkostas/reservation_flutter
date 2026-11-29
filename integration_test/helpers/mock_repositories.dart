import 'package:mocktail/mocktail.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/auth_repository.dart';
import 'package:antigravity_client/repositories/reservation_repository.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockReservationRepository extends Mock implements ReservationRepository {}

class MockRestaurantRepository extends Mock implements RestaurantRepository {}

/// Wraps [items] as one complete page — no cursor, `hasMore: false`,
/// `total` = the item count. For stubbing the paginated repository methods
/// (`getPage`, `get…ReservationsPage`) with a fixed list.
PagedResult<T> singlePage<T>(List<T> items) => PagedResult<T>(
  items: items,
  meta: PageMeta(hasMore: false, total: items.length),
);
