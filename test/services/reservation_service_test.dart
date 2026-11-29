/// Unit tests for ReservationService.
/// Type: unit (DioClient + Dio mocked with mocktail — two-level mock).
/// Covers: getMyReservationsPage, getOwnerReservationsPage, create, update,
///   cancel, resolve — each: hits the ROOT.md verb + ApiConstants path and
///   unwraps the `data` envelope into a raw Map/List (cancel: completes, no
///   payload; page methods: a `data` list + `meta` map record);
///   rethrows the interceptor's AppException unchanged; falls back to
///   'Unexpected error' (statusCode 0) when DioException.error is not an
///   AppException. create/update send request.toMap() as the body (create with
///   restaurantId in the path); resolve sends `{'status': 'no-show'}` for noShow.
///   Page methods (cursor-pagination plan contract): `view` as 'upcoming' /
///   'history', `limit` always, `cursor` only when given, owner `search` only
///   when non-empty. getMyReservationsPage rethrows UnauthorizedException
///   unchanged.
/// Not yet covered: none.
/// Possible expansions: malformed envelope (missing/mistyped `data` → uncaught
///   TypeError); UnauthorizedException on the other methods.
library;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/api_constants.dart';
import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/models/app_exception.dart';
import 'package:antigravity_client/models/requests/requests.dart';
import 'package:antigravity_client/services/dio_client.dart';
import 'package:antigravity_client/services/reservation_service.dart';

class MockDioClient extends Mock implements DioClient {}

class MockDio extends Mock implements Dio {}

/// Wraps [payload] in the backend success envelope, as Dio would return it.
Response<dynamic> envelope(String path, Object? payload) => Response<dynamic>(
  requestOptions: RequestOptions(path: path),
  data: <String, dynamic>{'success': true, 'data': payload},
);

/// Wraps [items] + [meta] in the paginated success envelope (plan contract).
Response<dynamic> pagedEnvelope(
  String path,
  List<Object> items,
  Map<String, dynamic> meta,
) => Response<dynamic>(
  requestOptions: RequestOptions(path: path),
  data: <String, dynamic>{'success': true, 'data': items, 'meta': meta},
);

/// A DioException whose `.error` is [error] — mirrors what the interceptor produces.
DioException dioError(String path, Object? error) => DioException(
  requestOptions: RequestOptions(path: path),
  error: error,
);

/// Matches the service's generic fallback exception.
final Matcher isUnexpectedError = isA<AppException>()
    .having((e) => e.message, 'message', 'Unexpected error')
    .having((e) => e.statusCode, 'statusCode', 0);

void main() {
  late MockDioClient client;
  late MockDio dio;
  late ReservationService service;

  // Two-level mock: the service reaches through DioClient to the raw Dio.
  setUp(() {
    client = MockDioClient();
    dio = MockDio();
    when(() => client.dio).thenReturn(dio);
    service = ReservationService(client);
  });

  // Raw wire-shape fixture — the service traffics in untyped maps (DATA_FLOW.md).
  const reservationMap = <String, dynamic>{'id': 'res1', 'status': 'active'};
  const apiError = AppException(
    message: 'Forbidden',
    statusCode: 403,
    code: 'FORBIDDEN',
  );
  final socketError = Exception('socket closed');

  // Plan contract §Response envelope: `meta` sits next to `data`.
  const metaMap = <String, dynamic>{
    'nextCursor': null,
    'hasMore': false,
    'total': 1,
  };

  /// Stubs a GET on [path] (any query) to answer [respond]'s result.
  void stubGet(String path, Response<dynamic> Function() respond) {
    when(
      () => dio.get<dynamic>(
        path,
        queryParameters: any(named: 'queryParameters'),
      ),
    ).thenAnswer((_) async => respond());
  }

  /// Stubs a GET on [path] (any query) to throw a DioException carrying [error].
  void stubGetError(String path, Object? error) {
    when(
      () => dio.get<dynamic>(
        path,
        queryParameters: any(named: 'queryParameters'),
      ),
    ).thenThrow(dioError(path, error));
  }

  /// The query map of the single GET made on [path].
  Map<String, dynamic> capturedQuery(String path) =>
      verify(
            () => dio.get<dynamic>(
              path,
              queryParameters: captureAny(named: 'queryParameters'),
            ),
          ).captured.single
          as Map<String, dynamic>;

  group('getMyReservationsPage', () {
    const path = ApiConstants.myReservations;

    test('returns the raw data list and meta map of the envelope', () async {
      stubGet(path, () => pagedEnvelope(path, [reservationMap], metaMap));

      final result = await service.getMyReservationsPage(
        view: ReservationView.upcoming,
        limit: 50,
      );

      expect(result.items, [reservationMap]);
      expect(result.meta, metaMap);
    });

    test('first page sends `view` + `limit` — no cursor key', () async {
      stubGet(path, () => pagedEnvelope(path, [reservationMap], metaMap));

      await service.getMyReservationsPage(
        view: ReservationView.upcoming,
        limit: 50,
      );

      expect(capturedQuery(path), {'view': 'upcoming', 'limit': 50});
    });

    test('next page sends `view`, `limit` and the cursor unchanged', () async {
      stubGet(path, () => pagedEnvelope(path, [reservationMap], metaMap));

      await service.getMyReservationsPage(
        view: ReservationView.history,
        cursor: 'cursor-2',
        limit: 50,
      );

      expect(capturedQuery(path), {
        'view': 'history',
        'limit': 50,
        'cursor': 'cursor-2',
      });
    });

    test('rethrows the AppException carried by the DioException', () {
      stubGetError(path, apiError);

      expect(
        service.getMyReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
        throwsA(same(apiError)),
      );
    });

    // Customer-only route: a 401 must surface as UnauthorizedException, not be
    // flattened into the generic fallback (DATA_FLOW.md — AppException flow).
    test('rethrows UnauthorizedException unchanged', () {
      const unauthorized = UnauthorizedException();
      stubGetError(path, unauthorized);

      expect(
        service.getMyReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
        throwsA(same(unauthorized)),
      );
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        stubGetError(path, socketError);

        expect(
          service.getMyReservationsPage(
            view: ReservationView.upcoming,
            limit: 50,
          ),
          throwsA(isUnexpectedError),
        );
      },
    );
  });

  group('getOwnerReservationsPage', () {
    const path = ApiConstants.ownerReservations;

    test('returns the raw data list and meta map of the envelope', () async {
      stubGet(path, () => pagedEnvelope(path, [reservationMap], metaMap));

      final result = await service.getOwnerReservationsPage(
        view: ReservationView.history,
        limit: 50,
      );

      expect(result.items, [reservationMap]);
      expect(result.meta, metaMap);
    });

    test(
      'sends `search` when non-empty, with `view`, `limit`, `cursor`',
      () async {
        stubGet(path, () => pagedEnvelope(path, [reservationMap], metaMap));

        await service.getOwnerReservationsPage(
          view: ReservationView.upcoming,
          search: 'john smi',
          cursor: 'cursor-2',
          limit: 50,
        );

        expect(capturedQuery(path), {
          'view': 'upcoming',
          'limit': 50,
          'search': 'john smi',
          'cursor': 'cursor-2',
        });
      },
    );

    test('omits `search` when it is null', () async {
      stubGet(path, () => pagedEnvelope(path, [reservationMap], metaMap));

      await service.getOwnerReservationsPage(
        view: ReservationView.history,
        limit: 50,
      );

      expect(capturedQuery(path), {'view': 'history', 'limit': 50});
    });

    test('omits `search` when it is empty', () async {
      stubGet(path, () => pagedEnvelope(path, [reservationMap], metaMap));

      await service.getOwnerReservationsPage(
        view: ReservationView.history,
        search: '',
        limit: 50,
      );

      expect(capturedQuery(path), {'view': 'history', 'limit': 50});
    });

    test('rethrows the AppException carried by the DioException', () {
      stubGetError(path, apiError);

      expect(
        service.getOwnerReservationsPage(
          view: ReservationView.upcoming,
          limit: 50,
        ),
        throwsA(same(apiError)),
      );
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        stubGetError(path, null);

        expect(
          service.getOwnerReservationsPage(
            view: ReservationView.upcoming,
            limit: 50,
          ),
          throwsA(isUnexpectedError),
        );
      },
    );
  });

  group('create', () {
    const restaurantId = 'r1';
    final path = ApiConstants.createReservation(restaurantId);
    final request = CreateReservationRequest(
      scheduledAt: DateTime.utc(2026, 12, 1, 18),
      people: 4,
    );

    test(
      'POSTs request.toMap() to the restaurant path and returns the unwrapped map',
      () async {
        when(
          () => dio.post<dynamic>(path, data: any(named: 'data')),
        ).thenAnswer((_) async => envelope(path, reservationMap));

        expect(await service.create(restaurantId, request), reservationMap);
        final sentBody = verify(
          () => dio.post<dynamic>(path, data: captureAny(named: 'data')),
        ).captured.single;
        expect(sentBody, request.toMap());
      },
    );

    test('rethrows the AppException carried by the DioException', () {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, apiError));

      expect(service.create(restaurantId, request), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        when(
          () => dio.post<dynamic>(path, data: any(named: 'data')),
        ).thenThrow(dioError(path, socketError));

        expect(
          service.create(restaurantId, request),
          throwsA(isUnexpectedError),
        );
      },
    );
  });

  group('update', () {
    const id = 'res1';
    final path = ApiConstants.updateReservation(id);
    const request = UpdateReservationRequest(people: 6);

    test('PUTs request.toMap() and returns the unwrapped map', () async {
      when(
        () => dio.put<dynamic>(path, data: any(named: 'data')),
      ).thenAnswer((_) async => envelope(path, reservationMap));

      expect(await service.update(id, request), reservationMap);
      final sentBody = verify(
        () => dio.put<dynamic>(path, data: captureAny(named: 'data')),
      ).captured.single;
      expect(sentBody, request.toMap());
    });

    test('rethrows the AppException carried by the DioException', () {
      when(
        () => dio.put<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, apiError));

      expect(service.update(id, request), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        when(
          () => dio.put<dynamic>(path, data: any(named: 'data')),
        ).thenThrow(dioError(path, socketError));

        expect(service.update(id, request), throwsA(isUnexpectedError));
      },
    );
  });

  group('cancel', () {
    const id = 'res1';
    final path = ApiConstants.cancelReservation(id);

    test('DELETEs the reservation path and completes', () async {
      when(
        () => dio.delete<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, null));

      await service.cancel(id);

      verify(() => dio.delete<dynamic>(path)).called(1);
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.delete<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.cancel(id), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        when(
          () => dio.delete<dynamic>(path),
        ).thenThrow(dioError(path, socketError));

        expect(service.cancel(id), throwsA(isUnexpectedError));
      },
    );
  });

  group('resolve', () {
    const id = 'res1';
    final path = ApiConstants.resolveReservation(id);
    const request = ResolveReservationRequest(status: ReservationStatus.noShow);

    // The API spells the status 'no-show' (DATA_FLOW.md no-show mapping) — assert
    // the literal wire body so the contract is pinned where it leaves the app.
    test("POSTs {'status': 'no-show'} and returns the unwrapped map", () async {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenAnswer((_) async => envelope(path, reservationMap));

      expect(await service.resolve(id, request), reservationMap);
      final sentBody = verify(
        () => dio.post<dynamic>(path, data: captureAny(named: 'data')),
      ).captured.single;
      expect(sentBody, {'status': 'no-show'});
    });

    test('rethrows the AppException carried by the DioException', () {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, apiError));

      expect(service.resolve(id, request), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        when(
          () => dio.post<dynamic>(path, data: any(named: 'data')),
        ).thenThrow(dioError(path, socketError));

        expect(service.resolve(id, request), throwsA(isUnexpectedError));
      },
    );
  });
}
