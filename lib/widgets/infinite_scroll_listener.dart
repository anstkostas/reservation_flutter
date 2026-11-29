import 'package:material_ui/material_ui.dart';

import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';

/// Wraps a scrollable and calls [onLoadMore] when it nears its end.
///
/// Two notifications are watched because each covers a case the other misses:
/// - [ScrollNotification] — the user scrolls towards the end.
/// - [ScrollMetricsNotification] — the content size changed, including the
///   first layout. A first page too short to fill the viewport never scrolls,
///   so without this the next page would never load (`extentAfter` is already 0).
///
/// Only notifications from the directly wrapped scrollable (`depth == 0`)
/// count — a nested scrollable (e.g. a horizontally scrolling table) reaching
/// its own end must not load more rows.
///
/// [onLoadMore] can fire several times while the end is in view; pass
/// `enabled: false` while a request is in flight, after a failure (the UI
/// offers a retry instead), or when there is nothing more to load. Cubits
/// guard against duplicate calls as well.
class InfiniteScrollListener extends StatelessWidget {
  const InfiniteScrollListener({
    super.key,
    required this.enabled,
    required this.onLoadMore,
    required this.child,
  });

  /// Distance from the end (in logical pixels) at which the next page is
  /// requested — early enough that it usually arrives before the user hits
  /// the bottom.
  static const double loadMoreThreshold = 300;

  /// Whether reaching the end should call [onLoadMore].
  final bool enabled;

  final VoidCallback onLoadMore;

  /// The scrollable to watch (ListView, GridView, CustomScrollView, …).
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        _maybeLoadMore(notification.depth, notification.metrics);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          _maybeLoadMore(notification.depth, notification.metrics);
          return false;
        },
        child: child,
      ),
    );
  }

  void _maybeLoadMore(int depth, ScrollMetrics metrics) {
    if (!enabled || depth != 0) return;
    if (metrics.extentAfter < loadMoreThreshold) onLoadMore();
  }
}

/// The last row of an infinitely scrolled list: a spinner while the next page
/// loads, or a message + retry button when it failed. Empty otherwise.
///
/// Lives next to [InfiniteScrollListener] because every list wrapped in one
/// shows this footer.
class LoadMoreFooter extends StatelessWidget {
  const LoadMoreFooter({super.key, required this.list, required this.onRetry});

  final PagedList<Object?> list;

  /// Re-requests the failed page — usually the cubit's `loadMore`.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (list.isLoadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: CircularProgressIndicator(
            semanticsLabel: l10n.listLoadingMore,
          ),
        ),
      );
    }

    if (list.loadMoreFailed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.listLoadMoreFailed,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: Text(l10n.errorRetry)),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
