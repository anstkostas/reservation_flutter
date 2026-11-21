/// Unit tests for LocaleCubit.
/// Type: unit (SharedPreferencesAsync backed by an in-memory platform; DioClient
///   mocked with mocktail and registered in GetIt).
/// Covers: initial state is English; loadSavedLocale (saved preference wins over
///   the device locale; no preference → supported device locale (el); no
///   preference → unsupported device locale falls back to en; no preference +
///   device en emits en); setLocale (emits and sets header; en on a fresh
///   cubit still emits); setLanguage is called BEFORE the emit in both methods;
///   persistence round-trip (setLocale then a fresh cubit's loadSavedLocale);
///   isClosed guards (closed before the prefs read completes → no emit, no throw).
/// Not yet covered: the persistence key name ('app_locale') — oracle silent,
///   only exercised indirectly through the round-trip test.
library;

import 'dart:async';
import 'dart:ui' show Locale;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:antigravity_client/cubits/locale/locale_cubit.dart';
import 'package:antigravity_client/services/dio_client.dart';

class MockDioClient extends Mock implements DioClient {}

const _english = Locale('en');
const _greek = Locale('el');
const _french = Locale('fr');

void main() {
  late MockDioClient dioClient;

  setUp(() {
    dioClient = MockDioClient();
    GetIt.instance.registerSingleton<DioClient>(dioClient);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() => GetIt.instance.reset());

  test('initial state is the English locale', () {
    final cubit = LocaleCubit();
    expect(cubit.state, _english);
    cubit.close();
  });

  group('loadSavedLocale', () {
    blocTest<LocaleCubit, Locale>(
      'saved preference wins over the device locale: emits saved locale and sets header',
      setUp: () {
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.withData({'app_locale': 'el'});
      },
      build: LocaleCubit.new,
      act: (cubit) => cubit.loadSavedLocale(_french),
      expect: () => [_greek],
      verify: (_) => verify(() => dioClient.setLanguage('el')).called(1),
    );

    blocTest<LocaleCubit, Locale>(
      'no saved preference + supported device locale (el): emits device locale',
      build: LocaleCubit.new,
      act: (cubit) => cubit.loadSavedLocale(_greek),
      expect: () => [_greek],
      verify: (_) => verify(() => dioClient.setLanguage('el')).called(1),
    );

    blocTest<LocaleCubit, Locale>(
      'no saved preference + unsupported device locale (fr): falls back to en',
      build: LocaleCubit.new,
      act: (cubit) => cubit.loadSavedLocale(_french),
      expect: () => [_english],
      verify: (_) => verify(() => dioClient.setLanguage('en')).called(1),
    );

    blocTest<LocaleCubit, Locale>(
      'no saved preference + device en: emits en and sets header',
      build: LocaleCubit.new,
      act: (cubit) => cubit.loadSavedLocale(_english),
      expect: () => [_english],
      verify: (_) => verify(() => dioClient.setLanguage('en')).called(1),
    );

    test(
      'sets the Accept-Language header before emitting the locale',
      () async {
        final calls = <String>[];
        when(
          () => dioClient.setLanguage(any()),
        ).thenAnswer((_) => calls.add('setLanguage'));
        final cubit = LocaleCubit();
        cubit.stream.listen((_) => calls.add('emit'));

        await cubit.loadSavedLocale(_greek);
        await pumpEventQueue();

        expect(calls, ['setLanguage', 'emit']);
        await cubit.close();
      },
    );

    blocTest<LocaleCubit, Locale>(
      'isClosed guard: closed while the prefs read is in flight → no emit, no throw',
      setUp: () {
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.withData({'app_locale': 'el'});
      },
      build: LocaleCubit.new,
      act: (cubit) async {
        unawaited(cubit.loadSavedLocale(_english));
        await cubit.close();
        await pumpEventQueue();
      },
      expect: () => <Locale>[],
    );
  });

  group('setLocale', () {
    blocTest<LocaleCubit, Locale>(
      'emits the new locale and sets the header',
      build: LocaleCubit.new,
      act: (cubit) => cubit.setLocale(_greek),
      expect: () => [_greek],
      verify: (_) => verify(() => dioClient.setLanguage('el')).called(1),
    );

    blocTest<LocaleCubit, Locale>(
      'setting en on a fresh cubit emits en (first emit is never deduped) and sets the header',
      build: LocaleCubit.new,
      act: (cubit) => cubit.setLocale(_english),
      expect: () => [_english],
      verify: (_) => verify(() => dioClient.setLanguage('en')).called(1),
    );

    test(
      'sets the Accept-Language header before emitting the locale',
      () async {
        final calls = <String>[];
        when(
          () => dioClient.setLanguage(any()),
        ).thenAnswer((_) => calls.add('setLanguage'));
        final cubit = LocaleCubit();
        cubit.stream.listen((_) => calls.add('emit'));

        await cubit.setLocale(_greek);
        await pumpEventQueue();

        expect(calls, ['setLanguage', 'emit']);
        await cubit.close();
      },
    );

    test('persists the choice: a fresh cubit restores it on startup', () async {
      final first = LocaleCubit();
      await first.setLocale(_greek);
      await first.close();

      // Device locale is English, so only a persisted value can yield Greek.
      final second = LocaleCubit();
      await second.loadSavedLocale(_english);

      expect(second.state, _greek);
      await second.close();
    });

    blocTest<LocaleCubit, Locale>(
      'isClosed guard: closed while the prefs write is in flight → no emit, no throw',
      build: LocaleCubit.new,
      act: (cubit) async {
        unawaited(cubit.setLocale(_greek));
        await cubit.close();
        await pumpEventQueue();
      },
      expect: () => <Locale>[],
    );
  });
}
