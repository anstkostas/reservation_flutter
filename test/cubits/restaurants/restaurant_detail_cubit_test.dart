/// Unit tests for RestaurantDetailCubit.
/// Type: unit (repository mocked with mocktail).
/// Covers: fetchById success (forwards the id, threads the fetched restaurant
///   into Loaded); fetchById failure carrying message and code; failure with
///   null code; isClosed-guard: pre-Loaded (closed before the fetch result
///   arrives → only Loading).
/// Not yet covered: catch-block isClosed guard (on AppException catch — closing the cubit
///   between throw and catch is not realistically testable with blocTest).
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/cubits/restaurants/restaurant_detail_cubit.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';

class MockRestaurantRepository extends Mock implements RestaurantRepository {}

const _restaurant = RestaurantModel(
  id: 'rest-1',
  name: 'Taverna Nikos',
  description: 'Family taverna',
  address: '1 Ermou St, Athens',
  phone: '+302101234567',
  capacity: 40,
  logoUrl: 'https://example.com/logo.png',
  coverImageUrl: 'https://example.com/cover.png',
);

void main() {
  late MockRestaurantRepository repo;

  setUp(() => repo = MockRestaurantRepository());

  group('fetchById', () {
    blocTest<RestaurantDetailCubit, RestaurantDetailState>(
      'emits [Loading, Loaded] with the fetched restaurant and forwards the id',
      setUp: () => when(
        () => repo.getById('rest-1'),
      ).thenAnswer((_) async => _restaurant),
      build: () => RestaurantDetailCubit(repo),
      act: (cubit) => cubit.fetchById('rest-1'),
      expect: () => const [
        RestaurantDetailLoading(),
        RestaurantDetailLoaded(_restaurant),
      ],
      verify: (_) => verify(() => repo.getById('rest-1')).called(1),
    );

    blocTest<RestaurantDetailCubit, RestaurantDetailState>(
      'emits [Loading, Failure] carrying message and code when the fetch throws',
      setUp: () => when(() => repo.getById(any())).thenThrow(
        const AppException(
          message: 'Restaurant not found',
          statusCode: 404,
          code: 'RESTAURANT_NOT_FOUND',
        ),
      ),
      build: () => RestaurantDetailCubit(repo),
      act: (cubit) => cubit.fetchById('missing'),
      expect: () => const [
        RestaurantDetailLoading(),
        RestaurantDetailFailure(
          'Restaurant not found',
          code: 'RESTAURANT_NOT_FOUND',
        ),
      ],
    );

    blocTest<RestaurantDetailCubit, RestaurantDetailState>(
      'emits Failure with a null code when the server sent none',
      setUp: () => when(
        () => repo.getById(any()),
      ).thenThrow(const AppException(message: 'Network error', statusCode: 0)),
      build: () => RestaurantDetailCubit(repo),
      act: (cubit) => cubit.fetchById('rest-1'),
      expect: () => const [
        RestaurantDetailLoading(),
        RestaurantDetailFailure('Network error'),
      ],
    );
  });

  group('isClosed-guard', () {
    late Completer<RestaurantModel> suspendedFetch;

    blocTest<RestaurantDetailCubit, RestaurantDetailState>(
      'fetchById: emits only [Loading] when closed before the fetch result arrives',
      setUp: () {
        suspendedFetch = Completer<RestaurantModel>();
        when(
          () => repo.getById(any()),
        ).thenAnswer((_) => suspendedFetch.future);
      },
      build: () => RestaurantDetailCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetchById('rest-1'));
        await cubit.close();
        suspendedFetch.complete(_restaurant);
      },
      expect: () => const [RestaurantDetailLoading()],
    );
  });
}
