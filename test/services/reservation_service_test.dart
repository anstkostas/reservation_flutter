/// Unit tests for ReservationService.
/// Type: unit (DioClient + Dio mocked with mocktail — two-level mock).
/// Covers: getMyReservations, getOwnerReservations, create, update, cancel,
///   resolve — each: hits the ROOT.md verb + ApiConstants path and unwraps
///   the `data` envelope into a raw Map/List (cancel: completes, no payload);
///   rethrows the interceptor's AppException unchanged; falls back to
///   'Unexpected error' (statusCode 0) when DioException.error is not an
///   AppException. create/update send request.toMap() as the body (create with
///   restaurantId in the path); resolve sends `{'status': 'no-show'}` for noShow.
///   getMyReservations rethrows UnauthorizedException unchanged.
/// Not yet covered: none.
/// Possible expansions: malformed envelope (missing/mistyped `data` → uncaught
///   TypeError); UnauthorizedException on the other methods.
library;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/api_constants.dart';
import 'package:antigravity_client/constants/reservation_status.dart';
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

/// A DioException whose `.error` is [error] — mirrors what the interceptor produces.
DioException dioError(String path, Object? error) =>
    DioException(requestOptions: RequestOptions(path: path), error: error);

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

  group('getMyReservations', () {
    const path = ApiConstants.myReservations;

    test('GETs the endpoint and returns the unwrapped list', () async {
      when(
        () => dio.get<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, [reservationMap]));

      expect(await service.getMyReservations(), [reservationMap]);
      verify(() => dio.get<dynamic>(path)).called(1);
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.getMyReservations(), throwsA(same(apiError)));
    });

    // Customer-only route: a 401 must surface as UnauthorizedException, not be
    // flattened into the generic fallback (DATA_FLOW.md — AppException flow).
    test('rethrows UnauthorizedException unchanged', () {
      const unauthorized = UnauthorizedException();
      when(
        () => dio.get<dynamic>(path),
      ).thenThrow(dioError(path, unauthorized));

      expect(service.getMyReservations(), throwsA(same(unauthorized)));
    });

    // regression-guard: not in spec
    test('throws the generic fallback when the error is not an AppException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, socketError));

      expect(service.getMyReservations(), throwsA(isUnexpectedError));
    });
  });

  group('getOwnerReservations', () {
    const path = ApiConstants.ownerReservations;

    test('GETs the endpoint and returns the unwrapped list', () async {
      when(
        () => dio.get<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, [reservationMap]));

      expect(await service.getOwnerReservations(), [reservationMap]);
      verify(() => dio.get<dynamic>(path)).called(1);
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.getOwnerReservations(), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test('throws the generic fallback when the error is not an AppException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, null));

      expect(service.getOwnerReservations(), throwsA(isUnexpectedError));
    });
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
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, socketError));

      expect(service.create(restaurantId, request), throwsA(isUnexpectedError));
    });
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
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.put<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, socketError));

      expect(service.update(id, request), throwsA(isUnexpectedError));
    });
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
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.delete<dynamic>(path),
      ).thenThrow(dioError(path, socketError));

      expect(service.cancel(id), throwsA(isUnexpectedError));
    });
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
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, socketError));

      expect(service.resolve(id, request), throwsA(isUnexpectedError));
    });
  });
}
