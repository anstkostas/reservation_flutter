/// Unit tests for UnownedRestaurantCubit.
/// Type: unit (repository mocked with mocktail).
/// Covers: fetchUnowned success (threads the fetched restaurants into Loaded);
///   success with an empty list (every restaurant already owned); failure
///   carrying the message and code; isClosed-guard: pre-Loaded (closed before the fetch
///   result arrives → only Loading).
/// Not yet covered: catch-block isClosed guard (on AppException catch — closing the cubit
///   between throw and catch is not realistically testable with blocTest).
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/cubits/restaurants/unowned_restaurant_cubit.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';

class MockRestaurantRepository extends Mock implements RestaurantRepository {}

const _unownedRestaurant = RestaurantModel(
  id: 'rest-7',
  name: 'Psarotaverna Thalassa',
  description: 'Seafood by the harbour',
  address: '12 Akti Miaouli, Piraeus',
  phone: '+302104567890',
  capacity: 60,
  logoUrl: 'https://example.com/logo.png',
  coverImageUrl: 'https://example.com/cover.png',
);

void main() {
  late MockRestaurantRepository repo;

  setUp(() => repo = MockRestaurantRepository());

  group('fetchUnowned', () {
    blocTest<UnownedRestaurantCubit, UnownedRestaurantState>(
      'emits [Loading, Loaded] threading the fetched restaurants when the fetch succeeds',
      setUp: () => when(
        () => repo.getUnowned(),
      ).thenAnswer((_) async => const [_unownedRestaurant]),
      build: () => UnownedRestaurantCubit(repo),
      act: (cubit) => cubit.fetchUnowned(),
      expect: () => const [
        UnownedLoading(),
        UnownedLoaded([_unownedRestaurant]),
      ],
      verify: (_) => verify(() => repo.getUnowned()).called(1),
    );

    blocTest<UnownedRestaurantCubit, UnownedRestaurantState>(
      'emits [Loading, Loaded] with an empty list when every restaurant already has an owner',
      setUp: () => when(
        () => repo.getUnowned(),
      ).thenAnswer((_) async => const <RestaurantModel>[]),
      build: () => UnownedRestaurantCubit(repo),
      act: (cubit) => cubit.fetchUnowned(),
      expect: () => const [UnownedLoading(), UnownedLoaded([])],
    );

    blocTest<UnownedRestaurantCubit, UnownedRestaurantState>(
      'emits [Loading, Failure] carrying the message and code when the fetch throws',
      setUp: () => when(() => repo.getUnowned()).thenThrow(
        const AppException(
          message: 'Server error',
          statusCode: 500,
          code: 'INTERNAL',
        ),
      ),
      build: () => UnownedRestaurantCubit(repo),
      act: (cubit) => cubit.fetchUnowned(),
      expect: () => const [
        UnownedLoading(),
        UnownedFailure('Server error', code: 'INTERNAL'),
      ],
    );
  });

  group('isClosed-guard', () {
    late Completer<List<RestaurantModel>> suspendedFetch;

    blocTest<UnownedRestaurantCubit, UnownedRestaurantState>(
      'fetchUnowned: emits only [Loading] when closed before the fetch result arrives',
      setUp: () {
        suspendedFetch = Completer<List<RestaurantModel>>();
        when(() => repo.getUnowned()).thenAnswer((_) => suspendedFetch.future);
      },
      build: () => UnownedRestaurantCubit(repo),
      act: (cubit) async {
        unawaited(cubit.fetchUnowned());
        await cubit.close();
        suspendedFetch.complete(const [_unownedRestaurant]);
      },
      expect: () => const [UnownedLoading()],
    );
  });
}
