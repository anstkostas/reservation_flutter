/// Unit tests for RestaurantRepository.
/// Type: unit (RestaurantService mocked with mocktail).
/// Covers: getPage — raw items + meta record → `PagedResult<RestaurantModel>`
///   (meta → PageMeta incl. last page with null cursor; empty page; cursor +
///   limit forwarded); getUnowned — raw list → `List<RestaurantModel>` (incl.
///   empty list; unowned → ownerId null); getById — forwards id, raw map →
///   RestaurantModel; getOwn, updateOwn — raw map → RestaurantPrivateModel with
///   description {en, el} (incl. el null); updateOwn forwards the request
///   unchanged; every method lets the service's AppException propagate
///   unchanged (no try/catch).
/// Not yet covered: none.
/// Possible expansions: malformed payloads (missing required field / wrong
///   type → fromJson TypeError); non-AppException errors from the service.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';
import 'package:antigravity_client/services/restaurant_service.dart';

class MockRestaurantService extends Mock implements RestaurantService {}

void main() {
  late MockRestaurantService service;
  late RestaurantRepository repo;

  setUp(() {
    service = MockRestaurantService();
    repo = RestaurantRepository(service);
  });

  // Wire-shape fixtures mirror the backend DTOs (restaurantDTO.ts:
  // restaurantOutputDTO / restaurantPrivateOutputDTO) — the API contract, not
  // the Dart model, is the oracle for what fromJson receives.
  const publicJson = <String, dynamic>{
    'id': 'r1',
    'name': 'Taverna',
    'description': 'Greek food',
    'address': '1 Main St',
    'phone': '2100000000',
    'capacity': 40,
    'logoUrl': 'https://img/logo.png',
    'coverImageUrl': 'https://img/cover.png',
    'ownerId': 'u1',
  };
  const publicModel = RestaurantModel(
    id: 'r1',
    name: 'Taverna',
    description: 'Greek food',
    address: '1 Main St',
    phone: '2100000000',
    capacity: 40,
    logoUrl: 'https://img/logo.png',
    coverImageUrl: 'https://img/cover.png',
    ownerId: 'u1',
  );

  const privateJson = <String, dynamic>{
    'id': 'r1',
    'name': 'Taverna',
    'description': {'en': 'Greek food', 'el': 'Ελληνικό φαγητό'},
    'address': '1 Main St',
    'phone': '2100000000',
    'capacity': 40,
    'logoUrl': 'https://img/logo.png',
    'coverImageUrl': 'https://img/cover.png',
    'ownerId': 'u1',
  };
  const privateModel = RestaurantPrivateModel(
    id: 'r1',
    name: 'Taverna',
    description: RestaurantDescription(en: 'Greek food', el: 'Ελληνικό φαγητό'),
    address: '1 Main St',
    phone: '2100000000',
    capacity: 40,
    logoUrl: 'https://img/logo.png',
    coverImageUrl: 'https://img/cover.png',
    ownerId: 'u1',
  );

  const apiError = AppException(
    message: 'Not found',
    statusCode: 404,
    code: 'NOT_FOUND',
  );

  group('getPage', () {
    // Wire shape of `meta` (paginationDTO.ts PageMeta).
    const moreMetaJson = <String, dynamic>{
      'nextCursor': 'cursor-2',
      'hasMore': true,
      'total': 42,
    };
    const lastMetaJson = <String, dynamic>{
      'nextCursor': null,
      'hasMore': false,
      'total': 1,
    };

    test('maps items to RestaurantModel and meta to PageMeta', () async {
      when(
        () => service.getPage(limit: 24),
      ).thenAnswer((_) async => (items: [publicJson], meta: moreMetaJson));

      expect(
        await repo.getPage(limit: 24),
        const PagedResult(
          items: [publicModel],
          meta: PageMeta(nextCursor: 'cursor-2', hasMore: true, total: 42),
        ),
      );
    });

    test('maps a last page — nextCursor null, hasMore false', () async {
      when(
        () => service.getPage(limit: 24),
      ).thenAnswer((_) async => (items: [publicJson], meta: lastMetaJson));

      final page = await repo.getPage(limit: 24);

      expect(page.meta, const PageMeta(hasMore: false, total: 1));
    });

    test('forwards cursor and limit to the service', () async {
      when(
        () => service.getPage(cursor: 'cursor-2', limit: 24),
      ).thenAnswer((_) async => (items: <dynamic>[], meta: lastMetaJson));

      await repo.getPage(cursor: 'cursor-2', limit: 24);

      verify(() => service.getPage(cursor: 'cursor-2', limit: 24)).called(1);
    });

    test('returns an empty item list when the page has none', () async {
      when(() => service.getPage(limit: 24)).thenAnswer(
        (_) async => (
          items: <dynamic>[],
          meta: <String, dynamic>{
            'nextCursor': null,
            'hasMore': false,
            'total': 0,
          },
        ),
      );

      final page = await repo.getPage(limit: 24);

      expect(page.items, isEmpty);
      expect(page.meta.total, 0);
    });

    test('lets the service AppException propagate unchanged', () {
      when(() => service.getPage(limit: 24)).thenThrow(apiError);

      expect(repo.getPage(limit: 24), throwsA(same(apiError)));
    });
  });

  group('getById', () {
    test('forwards the id and maps the raw map to a RestaurantModel', () async {
      when(() => service.getById('r1')).thenAnswer((_) async => publicJson);

      expect(await repo.getById('r1'), publicModel);
      verify(() => service.getById('r1')).called(1);
    });

    test('lets the service AppException propagate unchanged', () {
      when(() => service.getById('r1')).thenThrow(apiError);

      expect(repo.getById('r1'), throwsA(same(apiError)));
    });
  });

  group('getOwn', () {
    test('maps the private shape to a RestaurantPrivateModel', () async {
      when(() => service.getOwn()).thenAnswer((_) async => privateJson);

      expect(await repo.getOwn(), privateModel);
    });

    test('maps a null el translation to description.el == null', () async {
      final noGreek = Map<String, dynamic>.of(privateJson)
        ..['description'] = <String, dynamic>{'en': 'Greek food', 'el': null};
      when(() => service.getOwn()).thenAnswer((_) async => noGreek);

      final result = await repo.getOwn();

      expect(result.description, const RestaurantDescription(en: 'Greek food'));
    });

    test('lets the service AppException propagate unchanged', () {
      when(() => service.getOwn()).thenThrow(apiError);

      expect(repo.getOwn(), throwsA(same(apiError)));
    });
  });

  group('updateOwn', () {
    const request = UpdateRestaurantRequest(name: 'New name', capacity: 40);

    test(
      'forwards the request and maps the result to a RestaurantPrivateModel',
      () async {
        when(
          () => service.updateOwn(request),
        ).thenAnswer((_) async => privateJson);

        expect(await repo.updateOwn(request), privateModel);
        verify(() => service.updateOwn(request)).called(1);
      },
    );

    test('lets the service AppException propagate unchanged', () {
      when(() => service.updateOwn(request)).thenThrow(apiError);

      expect(repo.updateOwn(request), throwsA(same(apiError)));
    });
  });

  group('getUnowned', () {
    test('maps unowned restaurants with ownerId null', () async {
      final unownedJson = Map<String, dynamic>.of(publicJson)
        ..['ownerId'] = null;
      when(() => service.getUnowned()).thenAnswer((_) async => [unownedJson]);

      final result = await repo.getUnowned();

      expect(result, [publicModel.copyWith(ownerId: null)]);
      expect(result.single.ownerId, isNull);
    });

    test('returns an empty list when the service returns none', () async {
      when(() => service.getUnowned()).thenAnswer((_) async => <dynamic>[]);

      expect(await repo.getUnowned(), isEmpty);
    });

    test('lets the service AppException propagate unchanged', () {
      when(() => service.getUnowned()).thenThrow(apiError);

      expect(repo.getUnowned(), throwsA(same(apiError)));
    });
  });
}
