/// Unit tests for AuthService.
/// Type: unit (DioClient + Dio mocked with mocktail — two-level mock).
/// Covers: login, signup, getMe — each: hits the ROOT.md verb + ApiConstants
///   path and unwraps the `data` envelope (the user object, per the backend
///   userOutputDTO); rethrows the interceptor's AppException unchanged; falls
///   back to 'Unexpected error' (statusCode 0) when DioException.error is not an
///   AppException. login/signup send request.toMap() as the body. getMe
///   rethrows UnauthorizedException unchanged. logout — POSTs the logout path
///   then clears the cookie jar; clears cookies even when the call fails
///   (AppException rethrow + generic fallback).
/// Not yet covered: none.
/// Possible expansions: malformed envelope (missing/mistyped `data` → uncaught
///   TypeError); clearCookies itself throwing.
library;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/api_constants.dart';
import 'package:antigravity_client/models/app_exception.dart';
import 'package:antigravity_client/models/requests/requests.dart';
import 'package:antigravity_client/services/auth_service.dart';
import 'package:antigravity_client/services/dio_client.dart';

class MockDioClient extends Mock implements DioClient {}

class MockDio extends Mock implements Dio {}

/// Wraps [payload] in the backend success envelope, as Dio would return it.
Response<dynamic> envelope(String path, Object? payload) => Response<dynamic>(
  requestOptions: RequestOptions(path: path),
  data: <String, dynamic>{'success': true, 'data': payload},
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
  late AuthService service;

  // Two-level mock: the service reaches through DioClient to the raw Dio.
  // clearCookies() lives on DioClient itself (logout's finally block).
  setUp(() {
    client = MockDioClient();
    dio = MockDio();
    when(() => client.dio).thenReturn(dio);
    when(() => client.clearCookies()).thenAnswer((_) async {});
    service = AuthService(client);
  });

  // Backend login / signup / me all send the userOutputDTO object as `data` —
  // tokens travel only in httpOnly cookies, never in the body.
  const userMap = <String, dynamic>{
    'id': 'u1',
    'firstname': 'Nikos',
    'lastname': 'Georgiou',
    'email': 'nikos@example.com',
    'role': 'customer',
  };
  const apiError = AppException(
    message: 'Invalid credentials',
    statusCode: 401,
    code: 'AUTH_INVALID_CREDENTIALS',
  );
  final socketError = Exception('socket closed');

  group('login', () {
    const path = ApiConstants.login;
    const request = LoginRequest(
      email: 'nikos@example.com',
      password: 'secret123',
    );

    test('POSTs request.toMap() and returns the unwrapped user', () async {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenAnswer((_) async => envelope(path, userMap));

      expect(await service.login(request), userMap);
      final sentBody = verify(
        () => dio.post<dynamic>(path, data: captureAny(named: 'data')),
      ).captured.single;
      expect(sentBody, request.toMap());
    });

    test('rethrows the AppException carried by the DioException', () {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, apiError));

      expect(service.login(request), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        when(
          () => dio.post<dynamic>(path, data: any(named: 'data')),
        ).thenThrow(dioError(path, socketError));

        expect(service.login(request), throwsA(isUnexpectedError));
      },
    );
  });

  group('signup', () {
    const path = ApiConstants.signup;
    const request = SignupRequest(
      firstname: 'Nikos',
      lastname: 'Georgiou',
      email: 'nikos@example.com',
      password: 'secret123',
      restaurantId: 'r1',
    );

    test('POSTs request.toMap() and returns the unwrapped user', () async {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenAnswer((_) async => envelope(path, userMap));

      expect(await service.signup(request), userMap);
      final sentBody = verify(
        () => dio.post<dynamic>(path, data: captureAny(named: 'data')),
      ).captured.single;
      expect(sentBody, request.toMap());
    });

    test('rethrows the AppException carried by the DioException', () {
      when(
        () => dio.post<dynamic>(path, data: any(named: 'data')),
      ).thenThrow(dioError(path, apiError));

      expect(service.signup(request), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        when(
          () => dio.post<dynamic>(path, data: any(named: 'data')),
        ).thenThrow(dioError(path, socketError));

        expect(service.signup(request), throwsA(isUnexpectedError));
      },
    );
  });

  // Per the logout dartdoc: cookie clearing runs in `finally`, so local auth
  // state is wiped even when the API call fails — a failed logout must never
  // leave session cookies behind.
  group('logout', () {
    const path = ApiConstants.logout;

    test('POSTs the logout path, then clears the cookie jar', () async {
      when(
        () => dio.post<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, null));

      await service.logout();

      verifyInOrder([
        () => dio.post<dynamic>(path),
        () => client.clearCookies(),
      ]);
    });

    test('rethrows the AppException and still clears cookies', () async {
      when(() => dio.post<dynamic>(path)).thenThrow(dioError(path, apiError));

      await expectLater(service.logout(), throwsA(same(apiError)));
      verify(() => client.clearCookies()).called(1);
    });

    // regression-guard: not in spec (fallback shape); cookie clearing is in spec
    test('throws the generic fallback and still clears cookies', () async {
      when(
        () => dio.post<dynamic>(path),
      ).thenThrow(dioError(path, socketError));

      await expectLater(service.logout(), throwsA(isUnexpectedError));
      verify(() => client.clearCookies()).called(1);
    });
  });

  group('getMe', () {
    const path = ApiConstants.me;

    test('GETs the endpoint and returns the unwrapped user', () async {
      when(
        () => dio.get<dynamic>(path),
      ).thenAnswer((_) async => envelope(path, userMap));

      expect(await service.getMe(), userMap);
      verify(() => dio.get<dynamic>(path)).called(1);
    });

    // Startup session check: AuthBloc needs UnauthorizedException (not the
    // generic fallback) to emit AuthUnauthenticated.
    test('rethrows UnauthorizedException unchanged', () {
      const unauthorized = UnauthorizedException();
      when(
        () => dio.get<dynamic>(path),
      ).thenThrow(dioError(path, unauthorized));

      expect(service.getMe(), throwsA(same(unauthorized)));
    });

    test('rethrows the AppException carried by the DioException', () {
      when(() => dio.get<dynamic>(path)).thenThrow(dioError(path, apiError));

      expect(service.getMe(), throwsA(same(apiError)));
    });

    // regression-guard: not in spec
    test(
      'throws the generic fallback when the error is not an AppException',
      () {
        when(
          () => dio.get<dynamic>(path),
        ).thenThrow(dioError(path, socketError));

        expect(service.getMe(), throwsA(isUnexpectedError));
      },
    );
  });
}
