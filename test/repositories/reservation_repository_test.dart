/// Unit tests for ReservationRepository.
/// Type: unit (ReservationService mocked with mocktail).
/// Covers: getMyReservationsPage — customer-view JSON → ReservationModel
///   (restaurant fields populated, customer null) inside a PagedResult with
///   PageMeta, empty page, view/cursor/limit forwarded; getOwnerReservationsPage
///   — owner-view JSON → customer UserSummary populated, restaurant fields null,
///   API 'no-show' → ReservationStatus.noShow, view/search/cursor/limit
///   forwarded; create — restaurantId passed
///   separately + CreateReservationRequest(scheduledAt, people), result mapped;
///   update — id + UpdateReservationRequest (unset field stays null), result
///   mapped; cancel — forwards id; resolve — id + ResolveReservationRequest(status),
///   result mapped; every method lets the service's AppException propagate
///   unchanged; getMyReservationsPage rethrows UnauthorizedException unchanged.
/// Not yet covered: none.
/// Possible expansions: malformed payloads (unknown status string → ArgumentError,
///   missing required field → TypeError); UnauthorizedException on the other methods.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/reservation_repository.dart';
import 'package:antigravity_client/services/reservation_service.dart';

class MockReservationService extends Mock implements ReservationService {}

void main() {
  late MockReservationService service;
  late ReservationRepository repo;

  // Request models have no value equality, so calls are matched with any() and
  // inspected via captureAny() — both need a fallback per custom type.
  setUpAll(() {
    registerFallbackValue(
      CreateReservationRequest(scheduledAt: DateTime.utc(2026), people: 1),
    );
    registerFallbackValue(const UpdateReservationRequest());
    registerFallbackValue(
      const ResolveReservationRequest(status: ReservationStatus.completed),
    );
  });

  setUp(() {
    service = MockReservationService();
    repo = ReservationRepository(service);
  });

  // Wire-shape fixtures mirror the backend reservationOutputDTO and the
  // DOMAIN.md dual-view table: customer view carries restaurant fields and a
  // null customer; owner view carries a customer summary and NO restaurant keys
  // (the DTO's `restaurant?.name` is undefined → key omitted from the JSON).
  final scheduledAt = DateTime.utc(2026, 12, 1, 18);
  const scheduledAtIso = '2026-12-01T18:00:00.000Z';

  const customerViewJson = <String, dynamic>{
    'id': 'res1',
    'scheduledAt': scheduledAtIso,
    'people': 4,
    'status': 'active',
    'restaurantId': 'r1',
    'restaurantName': 'Taverna',
    'restaurantAddress': '1 Main St',
    'restaurantPhone': '2100000000',
    'customerId': 'u1',
    'customer': null,
  };
  final customerViewModel = ReservationModel(
    id: 'res1',
    scheduledAt: scheduledAt,
    people: 4,
    status: ReservationStatus.active,
    restaurantId: 'r1',
    customerId: 'u1',
    restaurantName: 'Taverna',
    restaurantAddress: '1 Main St',
    restaurantPhone: '2100000000',
  );

  const ownerViewJson = <String, dynamic>{
    'id': 'res2',
    'scheduledAt': scheduledAtIso,
    'people': 2,
    'status': 'no-show',
    'restaurantId': 'r1',
    'customerId': 'u2',
    'customer': {
      'id': 'u2',
      'firstname': 'Maria',
      'lastname': 'Papadopoulou',
      'email': 'maria@example.com',
    },
  };
  final ownerViewModel = ReservationModel(
    id: 'res2',
    scheduledAt: scheduledAt,
    people: 2,
    status: ReservationStatus.noShow,
    restaurantId: 'r1',
    customerId: 'u2',
    customer: const UserSummary(
      id: 'u2',
      firstname: 'Maria',
      lastname: 'Papadopoulou',
      email: 'maria@example.com',
    ),
  );

  const apiError = AppException(
    message: 'Validation failed',
    statusCode: 400,
    code: 'VALIDATION_ERROR',
  );

  // Wire shape of `meta` (paginationDTO.ts PageMeta).
  const metaJson = <String, dynamic>{
    'nextCursor': 'cursor-2',
    'hasMore': true,
    'total': 7,
  };
  const meta = PageMeta(nextCursor: 'cursor-2', hasMore: true, total: 7);

  group('getMyReservationsPage', () {
    test(
      'maps customer-view JSON — restaurant fields set, customer null — and meta',
      () async {
        when(
          () => service.getMyReservationsPage(
            view: ReservationView.upcoming,
            limit: 50,
          ),
        ).thenAnswer((_) async => (items: [customerViewJson], meta: metaJson));

        final page = await repo.getMyReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        );

        expect(page, PagedResult(items: [customerViewModel], meta: meta));
        expect(page.items.single.customer, isNull);
      },
    );

    test('forwards view, cursor and limit to the service', () async {
      when(
        () => service.getMyReservationsPage(
          view: ReservationView.history,
          cursor: 'cursor-2',
          limit: 50,
        ),
      ).thenAnswer((_) async => (items: <dynamic>[], meta: metaJson));

      await repo.getMyReservationsPage(
        view: ReservationView.history,
        cursor: 'cursor-2',
        limit: 50,
      );

      verify(
        () => service.getMyReservationsPage(
          view: ReservationView.history,
          cursor: 'cursor-2',
          limit: 50,
        ),
      ).called(1);
    });

    test('returns an empty item list when the page has none', () async {
      when(
        () => service.getMyReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
      ).thenAnswer((_) async => (items: <dynamic>[], meta: metaJson));

      final page = await repo.getMyReservationsPage(
        view: ReservationView.upcoming,
        limit: 50,
      );

      expect(page.items, isEmpty);
    });

    test('lets the service AppException propagate unchanged', () {
      when(
        () => service.getMyReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
      ).thenThrow(apiError);

      expect(
        repo.getMyReservationsPage(view: ReservationView.upcoming, limit: 50),
        throwsA(same(apiError)),
      );
    });

    test('rethrows UnauthorizedException unchanged', () {
      const unauthorized = UnauthorizedException();
      when(
        () => service.getMyReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
      ).thenThrow(unauthorized);

      expect(
        repo.getMyReservationsPage(view: ReservationView.upcoming, limit: 50),
        throwsA(same(unauthorized)),
      );
    });
  });

  group('getOwnerReservationsPage', () {
    test(
      'maps owner-view JSON — customer summary set, restaurant fields null, no-show → noShow',
      () async {
        when(
          () => service.getOwnerReservationsPage(
            view: ReservationView.history,
            limit: 50,
          ),
        ).thenAnswer((_) async => (items: [ownerViewJson], meta: metaJson));

        final page = await repo.getOwnerReservationsPage(
          view: ReservationView.history,
          limit: 50,
        );

        expect(page, PagedResult(items: [ownerViewModel], meta: meta));
        expect(page.items.single.status, ReservationStatus.noShow);
        expect(page.items.single.restaurantName, isNull);
      },
    );

    test('forwards view, search, cursor and limit to the service', () async {
      when(
        () => service.getOwnerReservationsPage(
          view: ReservationView.upcoming,
          search: 'maria',
          cursor: 'cursor-2',
          limit: 50,
        ),
      ).thenAnswer((_) async => (items: <dynamic>[], meta: metaJson));

      await repo.getOwnerReservationsPage(
        view: ReservationView.upcoming,
        search: 'maria',
        cursor: 'cursor-2',
        limit: 50,
      );

      verify(
        () => service.getOwnerReservationsPage(
          view: ReservationView.upcoming,
          search: 'maria',
          cursor: 'cursor-2',
          limit: 50,
        ),
      ).called(1);
    });

    test('lets the service AppException propagate unchanged', () {
      when(
        () => service.getOwnerReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
      ).thenThrow(apiError);

      expect(
        repo.getOwnerReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
        throwsA(same(apiError)),
      );
    });
  });

  group('create', () {
    test(
      'passes restaurantId separately with a CreateReservationRequest and maps the result',
      () async {
        when(
          () => service.create(any(), any()),
        ).thenAnswer((_) async => customerViewJson);

        final result = await repo.create(
          restaurantId: 'r1',
          scheduledAt: scheduledAt,
          people: 4,
        );

        expect(result, customerViewModel);
        final captured = verify(
          () => service.create(captureAny(), captureAny()),
        ).captured;
        expect(captured[0], 'r1');
        final request = captured[1] as CreateReservationRequest;
        expect(request.scheduledAt, scheduledAt);
        expect(request.people, 4);
      },
    );

    test('lets the service AppException propagate unchanged', () {
      when(() => service.create(any(), any())).thenThrow(apiError);

      expect(
        repo.create(restaurantId: 'r1', scheduledAt: scheduledAt, people: 4),
        throwsA(same(apiError)),
      );
    });
  });

  group('update', () {
    test(
      'passes the id with an UpdateReservationRequest and maps the result',
      () async {
        when(
          () => service.update(any(), any()),
        ).thenAnswer((_) async => customerViewJson);

        final result = await repo.update(
          id: 'res1',
          scheduledAt: scheduledAt,
          people: 4,
        );

        expect(result, customerViewModel);
        final captured = verify(
          () => service.update(captureAny(), captureAny()),
        ).captured;
        expect(captured[0], 'res1');
        final request = captured[1] as UpdateReservationRequest;
        expect(request.scheduledAt, scheduledAt);
        expect(request.people, 4);
      },
    );

    test(
      'leaves an unset field null in the request (partial update)',
      () async {
        when(
          () => service.update(any(), any()),
        ).thenAnswer((_) async => customerViewJson);

        await repo.update(id: 'res1', people: 6);

        final request =
            verify(() => service.update(any(), captureAny())).captured.single
                as UpdateReservationRequest;
        expect(request.people, 6);
        expect(request.scheduledAt, isNull);
      },
    );

    test('lets the service AppException propagate unchanged', () {
      when(() => service.update(any(), any())).thenThrow(apiError);

      expect(repo.update(id: 'res1', people: 6), throwsA(same(apiError)));
    });
  });

  group('cancel', () {
    test('forwards the id to the service', () async {
      when(() => service.cancel('res1')).thenAnswer((_) async {});

      await repo.cancel('res1');

      verify(() => service.cancel('res1')).called(1);
    });

    // cancel() returns the service future directly (not `async`), so a
    // synchronous thenThrow would escape before expect() sees a Future. The
    // real service is async — its errors arrive as a failed Future, so stub that.
    test('lets the service AppException propagate unchanged', () {
      when(
        () => service.cancel('res1'),
      ).thenAnswer((_) async => throw apiError);

      expect(repo.cancel('res1'), throwsA(same(apiError)));
    });
  });

  group('resolve', () {
    test(
      'passes the id with a ResolveReservationRequest and maps the result',
      () async {
        when(
          () => service.resolve(any(), any()),
        ).thenAnswer((_) async => ownerViewJson);

        final result = await repo.resolve(
          id: 'res2',
          status: ReservationStatus.noShow,
        );

        expect(result, ownerViewModel);
        final captured = verify(
          () => service.resolve(captureAny(), captureAny()),
        ).captured;
        expect(captured[0], 'res2');
        expect(
          (captured[1] as ResolveReservationRequest).status,
          ReservationStatus.noShow,
        );
      },
    );

    test('lets the service AppException propagate unchanged', () {
      when(() => service.resolve(any(), any())).thenThrow(apiError);

      expect(
        repo.resolve(id: 'res2', status: ReservationStatus.completed),
        throwsA(same(apiError)),
      );
    });
  });
}
