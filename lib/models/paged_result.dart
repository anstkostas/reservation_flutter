import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'page_meta.dart';

part 'paged_result.freezed.dart';

/// One page of typed items plus its [PageMeta], as returned by a repository.
///
/// No JSON support — the repository builds it from the service's raw
/// `items` + `meta` pair after mapping each item to its model.
@freezed
abstract class PagedResult<T> with _$PagedResult<T> {
  const factory PagedResult({required List<T> items, required PageMeta meta}) =
      _PagedResult<T>;
}
