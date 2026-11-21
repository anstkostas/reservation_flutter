/// Unit tests for OwnerRestaurantCubit.
/// Type: unit (repository mocked with mocktail).
/// Covers: fetch success + failure carrying message and code + failure with null
///   code; update success (dual-emit UpdateSuccess → Loaded with the re-fetched
///   data, request forwarded, no Loading emitted); update failure carrying
///   message, code and per-field details (no re-fetch); update failure with null
///   code/details; update when the post-update re-fetch throws
///   (regression-guard: not in spec); isClosed-guard: fetch pre-Loaded, update
///   pre-UpdateSuccess, update pre-Loaded.
/// Not yet covered: catch-block isClosed guard (on AppException catch — closing the cubit
///   between throw and catch is not realistically testable with blocTest).
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/cubits/restaurants/owner_restaurant_cubit.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';

class MockRestaurantRepository extends Mock implements RestaurantRepository {}

const _restaurant = RestaurantPrivateModel(
  id: 'rest-1',
  name: 'Taverna Nikos',
  description: RestaurantDescription(
    en: 'Family taverna',
    el: 'Οικογενειακή ταβέρνα',
  ),
  address: '1 Ermou St, Athens',
  phone: '+302101234567',
  capacity: 40,
  logoUrl: 'https://example.com/logo.png',
  coverImageUrl: 'https://example.com/cover.png',
  ownerId: 'owner-1',
);

const _updatedRestaurant = RestaurantPrivateModel(
  id: 'rest-1',
  name: 'Taverna Nikos & Sons',
  description: RestaurantDescription(
    en: 'Family taverna',
    el: 'Οικογενειακή ταβέρνα',
  ),
  address: '1 Ermou St, Athens',
  phone: '+302101234567',
  capacity: 50,
  logoUrl: 'https://example.com/logo.png',
  coverImageUrl: 'https://example.com/cover.png',
  ownerId: 'owner-1',
);

const _request = UpdateRestaurantRequest(
  name: 'Taverna Nikos & Sons',
  capacity: 50,
);

void main() {
  late MockRestaurantRepository repo;

  setUpAll(() => registerFallbackValue(_request));

  setUp(() => repo = MockRestaurantRepository());

  group('fetch', () {
    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'emits [Loading, Loaded] with the owner\'s restaurant when the fetch succeeds',
      setUp: () =>
          when(() => repo.getOwn()).thenAnswer((_) async => _restaurant),
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) => cubit.fetch(),
      expect: () => const [
        OwnerRestaurantLoading(),
        OwnerRestaurantLoaded(_restaurant),
      ],
      verify: (_) => verify(() => repo.getOwn()).called(1),
    );

    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'emits [Loading, Failure] carrying message and code when the fetch throws',
      setUp: () => when(() => repo.getOwn()).thenThrow(
        const AppException(
          message: 'No restaurant found for this owner',
          statusCode: 404,
          code: 'RESTAURANT_NOT_FOUND',
        ),
      ),
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) => cubit.fetch(),
      expect: () => const [
        OwnerRestaurantLoading(),
        OwnerRestaurantFailure(
          'No restaurant found for this owner',
          code: 'RESTAURANT_NOT_FOUND',
        ),
      ],
    );

    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'emits Failure with a null code when the server sent none',
      setUp: () => when(
        () => repo.getOwn(),
      ).thenThrow(const AppException(message: 'Network error', statusCode: 0)),
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) => cubit.fetch(),
      expect: () => const [
        OwnerRestaurantLoading(),
        OwnerRestaurantFailure('Network error'),
      ],
    );
  });

  group('update', () {
    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'emits [UpdateSuccess, Loaded] with re-fetched data, forwards the request, and never emits Loading',
      setUp: () {
        when(
          () => repo.updateOwn(_request),
        ).thenAnswer((_) async => _updatedRestaurant);
        when(() => repo.getOwn()).thenAnswer((_) async => _updatedRestaurant);
      },
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) => cubit.update(_request),
      expect: () => const [
        OwnerRestaurantUpdateSuccess(),
        OwnerRestaurantLoaded(_updatedRestaurant),
      ],
      verify: (_) {
        verify(() => repo.updateOwn(_request)).called(1);
        verify(() => repo.getOwn()).called(1);
      },
    );

    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'emits only UpdateFailure carrying message, code and per-field details, and does not re-fetch',
      setUp: () => when(() => repo.updateOwn(any())).thenThrow(
        const AppException(
          message: 'Validation failed',
          statusCode: 400,
          code: 'VALIDATION_ERROR',
          details: [
            {'field': 'capacity', 'message': 'Must be a positive number'},
          ],
        ),
      ),
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) => cubit.update(_request),
      expect: () => const [
        OwnerRestaurantUpdateFailure(
          'Validation failed',
          code: 'VALIDATION_ERROR',
          details: [
            {'field': 'capacity', 'message': 'Must be a positive number'},
          ],
        ),
      ],
      verify: (_) => verifyNever(() => repo.getOwn()),
    );

    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'emits UpdateFailure with null code and null details for a non-validation error',
      setUp: () => when(
        () => repo.updateOwn(any()),
      ).thenThrow(const AppException(message: 'Network error', statusCode: 0)),
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) => cubit.update(_request),
      expect: () => const [OwnerRestaurantUpdateFailure('Network error')],
    );

    // regression-guard: not in spec — the dartdoc lists only UpdateSuccess→Loaded
    // or UpdateFailure; it is silent on the re-fetch failing after a successful update.
    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'emits [UpdateSuccess, UpdateFailure] when the update succeeds but the re-fetch throws',
      setUp: () {
        when(
          () => repo.updateOwn(any()),
        ).thenAnswer((_) async => _updatedRestaurant);
        when(() => repo.getOwn()).thenThrow(
          const AppException(
            message: 'Server error',
            statusCode: 500,
            code: 'INTERNAL',
          ),
        );
      },
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) => cubit.update(_request),
      expect: () => const [
        OwnerRestaurantUpdateSuccess(),
        OwnerRestaurantUpdateFailure('Server error', code: 'INTERNAL'),
      ],
    );
  });

  group('isClosed-guard', () {
    late Completer<RestaurantPrivateModel> suspendedCall;

    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'fetch: emits only [Loading] when closed before the fetch result arrives',
      setUp: () {
        suspendedCall = Completer<RestaurantPrivateModel>();
        when(() => repo.getOwn()).thenAnswer((_) => suspendedCall.future);
      },
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetch());
        await cubit.close();
        suspendedCall.complete(_restaurant);
      },
      expect: () => const [OwnerRestaurantLoading()],
    );

    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'update: emits nothing when closed while the update call is in flight',
      setUp: () {
        suspendedCall = Completer<RestaurantPrivateModel>();
        when(
          () => repo.updateOwn(any()),
        ).thenAnswer((_) => suspendedCall.future);
      },
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) async {
        unawaited(cubit.update(_request));
        await cubit.close();
        suspendedCall.complete(_updatedRestaurant);
      },
      expect: () => const <OwnerRestaurantState>[],
      verify: (_) => verifyNever(() => repo.getOwn()),
    );

    blocTest<OwnerRestaurantCubit, OwnerRestaurantState>(
      'update: emits only [UpdateSuccess] when closed while the re-fetch is in flight',
      setUp: () {
        suspendedCall = Completer<RestaurantPrivateModel>();
        when(
          () => repo.updateOwn(any()),
        ).thenAnswer((_) async => _updatedRestaurant);
        when(() => repo.getOwn()).thenAnswer((_) => suspendedCall.future);
      },
      build: () => OwnerRestaurantCubit(repo),
      act: (cubit) async {
        unawaited(cubit.update(_request));
        // Let updateOwn complete and UpdateSuccess emit before suspending on the re-fetch.
        await Future<void>.delayed(Duration.zero);
        await cubit.close();
        suspendedCall.complete(_updatedRestaurant);
      },
      expect: () => const [OwnerRestaurantUpdateSuccess()],
    );
  });
}
