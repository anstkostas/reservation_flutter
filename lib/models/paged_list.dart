import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'paged_result.dart';

part 'paged_list.freezed.dart';

/// Client-side state of one infinitely scrolled list: the items loaded so far
/// plus what is needed to load the next page.
///
/// Held inside a cubit's `Loaded` state. Loading more never leaves `Loaded` —
/// the cubit flips [isLoadingMore] instead, and sets [loadMoreFailed] (keeping
/// [items]) when a next-page request fails.
@freezed
abstract class PagedList<T> with _$PagedList<T> {
  const PagedList._();

  const factory PagedList({
    required List<T> items,

    /// Cursor for the next page; `null` when [hasMore] is false.
    String? nextCursor,
    required bool hasMore,

    /// Count of all matching rows on the server — not `items.length`.
    required int total,

    /// A next-page request is in flight.
    @Default(false) bool isLoadingMore,

    /// The last next-page request failed — the UI offers a retry.
    @Default(false) bool loadMoreFailed,
  }) = _PagedList<T>;

  /// Builds the list from its first page.
  factory PagedList.fromFirstPage(PagedResult<T> page) => PagedList<T>(
    items: page.items,
    nextCursor: page.meta.nextCursor,
    hasMore: page.meta.hasMore,
    total: page.meta.total,
  );

  /// Whether reaching the end of the list should request the next page.
  ///
  /// False after a failure: the UI shows a retry button instead — otherwise a
  /// list too short to scroll would re-request the failed page in a loop.
  bool get canLoadMore => hasMore && !isLoadingMore && !loadMoreFailed;

  /// Returns a new list with [page]'s items appended after the current ones.
  ///
  /// Takes the new page's cursor, `hasMore` and `total` (the total can move
  /// between requests), and clears both loading flags.
  PagedList<T> append(PagedResult<T> page) => copyWith(
    items: [...items, ...page.items],
    nextCursor: page.meta.nextCursor,
    hasMore: page.meta.hasMore,
    total: page.meta.total,
    isLoadingMore: false,
    loadMoreFailed: false,
  );
}
