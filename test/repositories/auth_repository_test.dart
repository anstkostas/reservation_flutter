/// Unit tests for AuthRepository.
/// Type: unit (AuthService mocked with mocktail).
/// Covers: login — builds LoginRequest(email, password), maps user JSON →
///   UserModel; signup — builds SignupRequest (customer: restaurantId null;
///   owner: restaurantId forwarded), maps user JSON → UserModel with the
///   server-assigned role; logout — forwards to the service; getMe — maps user
///   JSON → UserModel, rethrows UnauthorizedException unchanged; every method
///   lets the service's AppException propagate unchanged.
/// Not yet covered: none.
/// Possible expansions: malformed payloads (unknown role string, missing
///   required field); UnauthorizedException on login/signup/logout.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/user_role.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/auth_repository.dart';
import 'package:antigravity_client/services/auth_service.dart';

class MockAuthService extends Mock implements AuthService {}

void main() {
  late MockAuthService service;
  late AuthRepository repo;

  // Request models have no value equality — match with any(), inspect via captureAny().
  setUpAll(() {
    registerFallbackValue(const LoginRequest(email: '', password: ''));
    registerFallbackValue(
      const SignupRequest(firstname: '', lastname: '', email: '', password: ''),
    );
  });

  setUp(() {
    service = MockAuthService();
    repo = AuthRepository(service);
  });

  // Wire shape mirrors the backend userOutputDTO — login, signup and /auth/me
  // all send the user object itself as `data` (tokens travel only in cookies).
  const customerJson = <String, dynamic>{
    'id': 'u1',
    'firstname': 'Nikos',
    'lastname': 'Georgiou',
    'email': 'nikos@example.com',
    'role': 'customer',
  };
  const customerModel = UserModel(
    id: 'u1',
    firstname: 'Nikos',
    lastname: 'Georgiou',
    email: 'nikos@example.com',
    role: UserRole.customer,
  );
  const ownerJson = <String, dynamic>{
    'id': 'u2',
    'firstname': 'Eleni',
    'lastname': 'Dimitriou',
    'email': 'eleni@example.com',
    'role': 'owner',
  };
  const ownerModel = UserModel(
    id: 'u2',
    firstname: 'Eleni',
    lastname: 'Dimitriou',
    email: 'eleni@example.com',
    role: UserRole.owner,
  );

  const apiError = AppException(
    message: 'Invalid credentials',
    statusCode: 401,
    code: 'AUTH_INVALID_CREDENTIALS',
  );

  group('login', () {
    test('builds a LoginRequest and maps the user', () async {
      when(() => service.login(any())).thenAnswer((_) async => customerJson);

      final result = await repo.login('nikos@example.com', 'secret123');

      expect(result, customerModel);
      final request =
          verify(() => service.login(captureAny())).captured.single
              as LoginRequest;
      expect(request.email, 'nikos@example.com');
      expect(request.password, 'secret123');
    });

    test('lets the service AppException propagate unchanged', () {
      when(() => service.login(any())).thenThrow(apiError);

      expect(repo.login('nikos@example.com', 'wrong'), throwsA(same(apiError)));
    });
  });

  group('signup', () {
    test(
      'customer: sends no restaurantId and maps the customer user',
      () async {
        when(() => service.signup(any())).thenAnswer((_) async => customerJson);

        final result = await repo.signup(
          firstname: 'Nikos',
          lastname: 'Georgiou',
          email: 'nikos@example.com',
          password: 'secret123',
        );

        expect(result, customerModel);
        final request =
            verify(() => service.signup(captureAny())).captured.single
                as SignupRequest;
        expect(request.firstname, 'Nikos');
        expect(request.lastname, 'Georgiou');
        expect(request.email, 'nikos@example.com');
        expect(request.password, 'secret123');
        expect(request.restaurantId, isNull);
      },
    );

    test('owner: forwards restaurantId and maps the owner user', () async {
      when(() => service.signup(any())).thenAnswer((_) async => ownerJson);

      final result = await repo.signup(
        firstname: 'Eleni',
        lastname: 'Dimitriou',
        email: 'eleni@example.com',
        password: 'secret123',
        restaurantId: 'r1',
      );

      expect(result, ownerModel);
      final request =
          verify(() => service.signup(captureAny())).captured.single
              as SignupRequest;
      expect(request.restaurantId, 'r1');
    });

    test('lets the service AppException propagate unchanged', () {
      when(() => service.signup(any())).thenThrow(apiError);

      expect(
        repo.signup(
          firstname: 'Nikos',
          lastname: 'Georgiou',
          email: 'nikos@example.com',
          password: 'secret123',
        ),
        throwsA(same(apiError)),
      );
    });
  });

  group('logout', () {
    test('forwards to the service', () async {
      when(() => service.logout()).thenAnswer((_) async {});

      await repo.logout();

      verify(() => service.logout()).called(1);
    });

    // logout() is a non-async passthrough — stub the error as a failed Future
    // (see test guide: "thenThrow breaks on non-async passthroughs").
    test('lets the service AppException propagate unchanged', () {
      when(() => service.logout()).thenAnswer((_) async => throw apiError);

      expect(repo.logout(), throwsA(same(apiError)));
    });
  });

  group('getMe', () {
    test('maps the current user', () async {
      when(() => service.getMe()).thenAnswer((_) async => ownerJson);

      expect(await repo.getMe(), ownerModel);
    });

    // AuthBloc relies on UnauthorizedException surfacing unchanged to emit
    // AuthUnauthenticated on startup (DATA_FLOW.md — AppException flow).
    test('rethrows UnauthorizedException unchanged', () {
      const unauthorized = UnauthorizedException();
      when(() => service.getMe()).thenThrow(unauthorized);

      expect(repo.getMe(), throwsA(same(unauthorized)));
    });

    test('lets the service AppException propagate unchanged', () {
      when(() => service.getMe()).thenThrow(apiError);

      expect(repo.getMe(), throwsA(same(apiError)));
    });
  });
}
