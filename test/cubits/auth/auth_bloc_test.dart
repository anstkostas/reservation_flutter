/// Unit tests for AuthBloc.
/// Type: unit (repository mocked with mocktail).
/// Covers: AuthCheckRequested success, 401 (UnauthorizedException) and non-401
///   AppException both → Unauthenticated (never Failure); AuthLoginRequested
///   success (forwards email/password) + failure threading message and code +
///   failure with null code; AuthSignupRequested success (forwards every field,
///   optional restaurantId) + failure with message and code; AuthLogoutRequested
///   emits Unauthenticated with no Loading, still emits Unauthenticated when the
///   server call throws; two concurrent logout events are serialized (the
///   second server call starts only after the first completes).
/// Not yet covered: none known. Non-AppException errors thrown by the repository
///   in check/login/signup are not caught by the bloc — intentionally not asserted.
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/constants.dart';
import 'package:antigravity_client/cubits/auth/auth_bloc.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/auth_repository.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

const _user = UserModel(
  id: 'user-1',
  firstname: 'Maria',
  lastname: 'Papadopoulou',
  email: 'maria@example.com',
  role: UserRole.customer,
);

void main() {
  late MockAuthRepository repo;

  setUp(() => repo = MockAuthRepository());

  group('AuthCheckRequested', () {
    blocTest<AuthBloc, AuthState>(
      'emits [Loading, Authenticated] when a session exists',
      setUp: () => when(() => repo.getMe()).thenAnswer((_) async => _user),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(const AuthCheckRequested()),
      expect: () => const [AuthLoading(), AuthAuthenticated(_user)],
      verify: (_) => verify(() => repo.getMe()).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'emits [Loading, Unauthenticated] (not Failure) on 401 — no active session',
      setUp: () =>
          when(() => repo.getMe()).thenThrow(const UnauthorizedException()),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(const AuthCheckRequested()),
      expect: () => const [AuthLoading(), AuthUnauthenticated()],
    );

    // The AuthBloc class doc and AuthFailure doc say Failure is reserved for
    // login/signup; AuthCheckRequested's own doc says Failure. Two docs outweigh
    // one — the event doc is treated as stale (see discrepancy report).
    blocTest<AuthBloc, AuthState>(
      'emits [Loading, Unauthenticated] (not Failure) on a non-401 AppException',
      setUp: () => when(
        () => repo.getMe(),
      ).thenThrow(const AppException(message: 'Server error', statusCode: 500)),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(const AuthCheckRequested()),
      expect: () => const [AuthLoading(), AuthUnauthenticated()],
    );
  });

  group('AuthLoginRequested', () {
    blocTest<AuthBloc, AuthState>(
      'emits [Loading, Authenticated] and forwards the credentials',
      setUp: () => when(
        () => repo.login('maria@example.com', 'secret123'),
      ).thenAnswer((_) async => _user),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(
        const AuthLoginRequested(
          email: 'maria@example.com',
          password: 'secret123',
        ),
      ),
      expect: () => const [AuthLoading(), AuthAuthenticated(_user)],
      verify: (_) =>
          verify(() => repo.login('maria@example.com', 'secret123')).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'emits [Loading, Failure] carrying message and code on AppException',
      setUp: () => when(() => repo.login(any(), any())).thenThrow(
        const AppException(
          message: 'Invalid credentials',
          statusCode: 401,
          code: 'AUTH_INVALID_CREDENTIALS',
        ),
      ),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(
        const AuthLoginRequested(email: 'a@b.com', password: 'wrong'),
      ),
      expect: () => const [
        AuthLoading(),
        AuthFailure('Invalid credentials', code: 'AUTH_INVALID_CREDENTIALS'),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'emits Failure with a null code when the server sent none',
      setUp: () => when(
        () => repo.login(any(), any()),
      ).thenThrow(const AppException(message: 'Network error', statusCode: 0)),
      build: () => AuthBloc(repo),
      act: (bloc) =>
          bloc.add(const AuthLoginRequested(email: 'a@b.com', password: 'x')),
      expect: () => const [AuthLoading(), AuthFailure('Network error')],
    );
  });

  group('AuthSignupRequested', () {
    blocTest<AuthBloc, AuthState>(
      'emits [Loading, Authenticated] and forwards every field incl. restaurantId',
      setUp: () => when(
        () => repo.signup(
          firstname: any(named: 'firstname'),
          lastname: any(named: 'lastname'),
          email: any(named: 'email'),
          password: any(named: 'password'),
          restaurantId: any(named: 'restaurantId'),
        ),
      ).thenAnswer((_) async => _user),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(
        const AuthSignupRequested(
          firstname: 'Maria',
          lastname: 'Papadopoulou',
          email: 'maria@example.com',
          password: 'secret123',
          restaurantId: 'rest-9',
        ),
      ),
      expect: () => const [AuthLoading(), AuthAuthenticated(_user)],
      verify: (_) => verify(
        () => repo.signup(
          firstname: 'Maria',
          lastname: 'Papadopoulou',
          email: 'maria@example.com',
          password: 'secret123',
          restaurantId: 'rest-9',
        ),
      ).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'forwards a null restaurantId when the signup is a plain customer account',
      setUp: () => when(
        () => repo.signup(
          firstname: any(named: 'firstname'),
          lastname: any(named: 'lastname'),
          email: any(named: 'email'),
          password: any(named: 'password'),
          restaurantId: any(named: 'restaurantId'),
        ),
      ).thenAnswer((_) async => _user),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(
        const AuthSignupRequested(
          firstname: 'Maria',
          lastname: 'Papadopoulou',
          email: 'maria@example.com',
          password: 'secret123',
        ),
      ),
      expect: () => const [AuthLoading(), AuthAuthenticated(_user)],
      verify: (_) => verify(
        () => repo.signup(
          firstname: 'Maria',
          lastname: 'Papadopoulou',
          email: 'maria@example.com',
          password: 'secret123',
          restaurantId: null,
        ),
      ).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'emits [Loading, Failure] carrying message and code on AppException',
      setUp: () =>
          when(
            () => repo.signup(
              firstname: any(named: 'firstname'),
              lastname: any(named: 'lastname'),
              email: any(named: 'email'),
              password: any(named: 'password'),
              restaurantId: any(named: 'restaurantId'),
            ),
          ).thenThrow(
            const AppException(
              message: 'Email already in use',
              statusCode: 409,
              code: 'USER_EMAIL_EXISTS',
            ),
          ),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(
        const AuthSignupRequested(
          firstname: 'Maria',
          lastname: 'Papadopoulou',
          email: 'maria@example.com',
          password: 'secret123',
        ),
      ),
      expect: () => const [
        AuthLoading(),
        AuthFailure('Email already in use', code: 'USER_EMAIL_EXISTS'),
      ],
    );
  });

  group('AuthLogoutRequested', () {
    blocTest<AuthBloc, AuthState>(
      'emits only [Unauthenticated] — no Loading state',
      setUp: () => when(() => repo.logout()).thenAnswer((_) async {}),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(const AuthLogoutRequested()),
      expect: () => const [AuthUnauthenticated()],
      verify: (_) => verify(() => repo.logout()).called(1),
    );

    blocTest<AuthBloc, AuthState>(
      'still emits Unauthenticated when the server logout call throws',
      setUp: () => when(
        () => repo.logout(),
      ).thenThrow(const AppException(message: 'Server down', statusCode: 500)),
      build: () => AuthBloc(repo),
      act: (bloc) => bloc.add(const AuthLogoutRequested()),
      expect: () => const [AuthUnauthenticated()],
    );

    // Two simultaneous triggers (user tap + Dio 401 interceptor): the second
    // handler must not start until the first has finished.
    late Completer<void> firstLogoutCall;
    // Counted by hand: mocktail's verify() does not re-count already-verified calls.
    late int logoutCallCount;

    blocTest<AuthBloc, AuthState>(
      'serializes two concurrent logout events — second call waits for the first',
      setUp: () {
        firstLogoutCall = Completer<void>();
        logoutCallCount = 0;
        when(() => repo.logout()).thenAnswer((_) {
          logoutCallCount++;
          return logoutCallCount == 1
              ? firstLogoutCall.future
              : Future<void>.value();
        });
      },
      build: () => AuthBloc(repo),
      act: (bloc) async {
        bloc
          ..add(const AuthLogoutRequested())
          ..add(const AuthLogoutRequested());
        await Future<void>.delayed(Duration.zero);
        // First handler is suspended on the server call; the second must not have started.
        expect(logoutCallCount, 1);
        firstLogoutCall.complete();
        // Let the queued second handler run to completion before verify().
        await pumpEventQueue();
      },
      // Equatable dedupes the second identical Unauthenticated emit.
      expect: () => const [AuthUnauthenticated()],
      verify: (_) => expect(logoutCallCount, 2),
    );
  });
}
