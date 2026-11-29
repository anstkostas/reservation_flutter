/// Unit tests for the hand-written logic on [PagedList] (not generated code).
/// Type: unit.
/// Oracle: cursor-pagination plan §Phase 3 step 3.1 — `fromFirstPage` builds
///   the list from page one; `append` concatenates items, takes the new
///   `nextCursor` / `hasMore` / `total`, and resets `isLoadingMore` and
///   `loadMoreFailed`. `canLoadMore` from its dartdoc (false while loading,
///   after a failure, or when there is nothing more).
/// Not yet covered: none.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:antigravity_client/models/models.dart';

void main() {
  group('fromFirstPage', () {
    test('copies items and meta; both flags start false', () {
      final list = PagedList.fromFirstPage(
        const PagedResult(
          items: ['a', 'b'],
          meta: PageMeta(nextCursor: 'c1', hasMore: true, total: 5),
        ),
      );

      expect(list.items, ['a', 'b']);
      expect(list.nextCursor, 'c1');
      expect(list.hasMore, isTrue);
      expect(list.total, 5);
      expect(list.isLoadingMore, isFalse);
      expect(list.loadMoreFailed, isFalse);
    });

    test('a single, complete page has no cursor and hasMore false', () {
      final list = PagedList.fromFirstPage(
        const PagedResult(
          items: ['a'],
          meta: PageMeta(hasMore: false, total: 1),
        ),
      );

      expect(list.nextCursor, isNull);
      expect(list.hasMore, isFalse);
    });
  });

  group('append', () {
    const loading = PagedList(
      items: ['a', 'b'],
      nextCursor: 'c1',
      hasMore: true,
      total: 5,
      isLoadingMore: true,
    );

    test('puts the new items after the existing ones, in order', () {
      final next = loading.append(
        const PagedResult(
          items: ['c', 'd'],
          meta: PageMeta(nextCursor: 'c2', hasMore: true, total: 5),
        ),
      );

      expect(next.items, ['a', 'b', 'c', 'd']);
    });

    test('takes the new page cursor, hasMore and total', () {
      final next = loading.append(
        const PagedResult(
          items: ['c'],
          meta: PageMeta(hasMore: false, total: 6),
        ),
      );

      expect(next.nextCursor, isNull);
      expect(next.hasMore, isFalse);
      expect(next.total, 6);
    });

    test('resets isLoadingMore and loadMoreFailed', () {
      const failedThenRetrying = PagedList(
        items: ['a'],
        nextCursor: 'c1',
        hasMore: true,
        total: 3,
        isLoadingMore: true,
        loadMoreFailed: true,
      );

      final next = failedThenRetrying.append(
        const PagedResult(
          items: ['b'],
          meta: PageMeta(nextCursor: 'c2', hasMore: true, total: 3),
        ),
      );

      expect(next.isLoadingMore, isFalse);
      expect(next.loadMoreFailed, isFalse);
    });

    test('leaves the original list unchanged (immutable)', () {
      loading.append(
        const PagedResult(
          items: ['c'],
          meta: PageMeta(hasMore: false, total: 3),
        ),
      );

      expect(loading.items, ['a', 'b']);
      expect(loading.isLoadingMore, isTrue);
    });
  });

  group('canLoadMore', () {
    const idle = PagedList<String>(items: [], hasMore: true, total: 9);

    test('true when more pages exist and nothing is in flight or failed', () {
      expect(idle.canLoadMore, isTrue);
    });

    test('false when there is nothing more', () {
      expect(idle.copyWith(hasMore: false).canLoadMore, isFalse);
    });

    test('false while a next page is loading', () {
      expect(idle.copyWith(isLoadingMore: true).canLoadMore, isFalse);
    });

    test('false after a failed next page — the UI retries explicitly', () {
      expect(idle.copyWith(loadMoreFailed: true).canLoadMore, isFalse);
    });
  });
}
