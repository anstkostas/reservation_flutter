import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'page_meta.freezed.dart';
part 'page_meta.g.dart';

/// The top-level `meta` field of a paginated API response.
///
/// Maps to the backend `PageMeta` shape (`paginationDTO.ts`).
@freezed
abstract class PageMeta with _$PageMeta {
  const factory PageMeta({
    /// Opaque cursor for the next page — pass it back unread.
    /// `null` when [hasMore] is false.
    String? nextCursor,
    required bool hasMore,

    /// Count of all rows matching the filters (view + search), ignoring the
    /// cursor. Used for tab labels.
    required int total,
  }) = _PageMeta;

  factory PageMeta.fromJson(Map<String, Object?> json) =>
      _$PageMetaFromJson(json);
}
