/// Unit tests for RestaurantService.
/// Type: unit (DioClient + Dio mocked with mocktail — two-level mock).
/// Covers: getAll, getById, getOwn, updateOwn, getUnowned — each: hits the
///   ApiConstants endpoint + unwraps the `data` envelope into a raw Map/List;
///   rethrows the interceptor's AppException unchanged; falls back to
///   'Unexpected error' (statusCode 0) when DioException.error is not an
///   AppException. updateOwn sends request.toMap() as the PUT body.
///   getOwn rethrows UnauthorizedException unchanged.
/// Not yet covered: none.
/// Possible expansions: malformed envelope (missing/mistyped `data` → uncaught
///   TypeError); non-DioException errors from Dio; UnauthorizedException on
///   the other methods.
library;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/api_constants.dart';
import 'package:antigravity_client/models/app_exception.dart';
import 'package:antigravity_client/models/requests/update_restaurant_request.dart';
import 'package:antigravity_client/services/dio_client.dart';
import 'package:antigravity_client/services/restaurant_service.dart';

class MockDioClient extends Mock implements DioClient {}

class MockDio extends Mock implements Dio {}

/// Wraps [payload] in the backend success envelope, as Dio would return it.
Response<dynamic> envelope(String path, Object payload) => Response<dynamic>(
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
  late RestaurantService service;

  // The service reaches through DioClient to the raw Dio (`_client.dio.get`),
  // so the client mock must hand back a Dio mock — mocking DioClient alone is not enough.
  setUp(() {
    client = MockDioClient();
    dio = MockDio();
    when(() => client.dio).thenReturn(dio);
    service = RestaurantService(client);
  });

  // Raw wire-shape fixtures: the service layer traffics in untyped maps by
  // design (DATA_FLOW.md) — typed models only appear in the repository.
  const restaurantMap = <String, dynamic>{'id': 'r1', 'name': 'Taverna'};
  const apiError = AppException(
    message: 'Not found',
    statusCode: 404,
    code: 'NOT_FOUND',
  );

  group('getAll', () {
    const path = ApiConstants.restaurants;

    test('returns the unwrapped restaurant list', () async {
      when(
        () => dio.get<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, [restaurantMap]));

      final result = await service.getAll();

      expect(result, [restaurantMap]);
      verify(() => dio.get<dynamic>(path)).called(1);
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.getAll(), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.get<dynamic>(path),
      ).thenThrow(dioError(path, Exception('socket closed')));

      expect(service.getAll(), throwsA(isUnexpectedError));
    });
  });

  group('getById', () {
    const id = 'r1';
    final path = ApiConstants.restaurantById(id);

    test('returns the unwrapped restaurant map', () async {
      when(
        () => dio.get<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, restaurantMap));

      final result = await service.getById(id);

      expect(result, restaurantMap);
      verify(() => dio.get<dynamic>(path)).called(1);
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.getById(id), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test('throws the generic fallback when the error is not an AppException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, null));

      expect(service.getById(id), throwsA(isUnexpectedError));
    });
  });

  group('getOwn', () {
    const path = ApiConstants.ownRestaurant;

    test('returns the unwrapped private restaurant map', () async {
      when(
        () => dio.get<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, restaurantMap));

      final result = await service.getOwn();

      expect(result, restaurantMap);
      verify(() => dio.get<dynamic>(path)).called(1);
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.getOwn(), throwsA(same(apiError)));
    });

    // Auth-required endpoint: a 401 must surface as UnauthorizedException, not
    // be flattened into the generic fallback (DATA_FLOW.md — AppException flow).
    test('rethrows UnauthorizedException unchanged', () {
      const unauthorized = UnauthorizedException();
      when(
        () => dio.get<dynamic>(path),
      ).thenThrow(dioError(path, unauthorized));

      expect(service.getOwn(), throwsA(same(unauthorized)));
    });

    // regression-guard: not in spec
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.get<dynamic>(path),
      ).thenThrow(dioError(path, Exception('socket closed')));

      expect(service.getOwn(), throwsA(isUnexpectedError));
    });
  });

  group('updateOwn', () {
    const path = ApiConstants.ownRestaurant;
    const request = UpdateRestaurantRequest(name: 'New name', capacity: 40);

    test('PUTs request.toMap() and returns the unwrapped restaurant map', () async {
      when(
        () => dio.put<dynamic>(path, data: any(named: 'data')),
      ).thenAnswer((_) async => envelope(path, restaurantMap));

      final result = await service.updateOwn(request);

      expect(result, restaurantMap);
      final sentBody = verify(
        () => dio.put<dynamic>(path, data: captureAny(named: 'data')),
      ).captured.single;
      expect(sentBody, request.toMap());
    });

    test('rethrows the AppException carried by the DioException', () {
      when(
        () => dio.put<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, apiError));

      expect(service.updateOwn(request), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.put<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, Exception('socket closed')));

      expect(service.updateOwn(request), throwsA(isUnexpectedError));
    });
  });

  group('getUnowned', () {
    const path = ApiConstants.unownedRestaurants;

    test('returns the unwrapped unowned-restaurant list', () async {
      when(
        () => dio.get<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, [restaurantMap]));

      final result = await service.getUnowned();

      expect(result, [restaurantMap]);
      verify(() => dio.get<dynamic>(path)).called(1);
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.getUnowned(), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test('throws the generic fallback when the error is not an AppException', () {
      when(
        () => dio.get<dynamic>(path),
      ).thenThrow(dioError(path, Exception('socket closed')));

      expect(service.getUnowned(), throwsA(isUnexpectedError));
    });
  });
}
