/// Widget tests for [InfiniteScrollListener] and [LoadMoreFooter].
///
/// Oracle: cursor-pagination plan §Phase 3 (3.4 + 3.6) — load more when the
/// scrollable is within 300 px of its end; a first page that doesn't fill the
/// viewport must trigger after layout (no user scroll); `enabled: false` never
/// triggers. The nested-scrollable case comes from the widget's dartdoc.
/// [LoadMoreFooter]: its dartdoc (spinner while loading, message + retry on
/// failure, empty otherwise); strings from the English ARB.
///
/// Default test surface is 800×600, so a 600 px tall list viewport.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/widgets/infinite_scroll_listener.dart';

const double _itemHeight = 50;

Widget _harness({
  required int itemCount,
  required bool enabled,
  required VoidCallback onLoadMore,
}) {
  return MaterialApp(
    home: Scaffold(
      body: InfiniteScrollListener(
        enabled: enabled,
        onLoadMore: onLoadMore,
        child: ListView.builder(
          itemCount: itemCount,
          itemExtent: _itemHeight,
          itemBuilder: (_, index) => Text('item $index'),
        ),
      ),
    ),
  );
}

void main() {
  late int loadMoreCalls;

  setUp(() => loadMoreCalls = 0);

  testWidgets('short content triggers once after layout, without scrolling', (
    tester,
  ) async {
    // 3 × 50 px = 150 px of content in a 600 px viewport → extentAfter == 0.
    await tester.pumpWidget(
      _harness(itemCount: 3, enabled: true, onLoadMore: () => loadMoreCalls++),
    );
    await tester.pump();

    expect(loadMoreCalls, 1);

    // Further frames with unchanged metrics must not re-trigger.
    await tester.pump(const Duration(milliseconds: 100));
    expect(loadMoreCalls, 1);
  });

  testWidgets('long content does not trigger until scrolled near the end', (
    tester,
  ) async {
    // 100 × 50 px = 5000 px of content; at the top extentAfter == 4400.
    await tester.pumpWidget(
      _harness(
        itemCount: 100,
        enabled: true,
        onLoadMore: () => loadMoreCalls++,
      ),
    );
    await tester.pump();
    expect(loadMoreCalls, 0);

    // Scroll to ~100 px from the end (< 300 px threshold).
    await tester.drag(find.byType(ListView), const Offset(0, -4300));
    await tester.pump();

    expect(loadMoreCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('scrolling that stays farther than 300 px from the end does not '
      'trigger', (tester) async {
    await tester.pumpWidget(
      _harness(
        itemCount: 100,
        enabled: true,
        onLoadMore: () => loadMoreCalls++,
      ),
    );
    // extentAfter goes 4400 → 2400.
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump();

    expect(loadMoreCalls, 0);
  });

  testWidgets('enabled: false never triggers — short content or scrolled to '
      'the end', (tester) async {
    await tester.pumpWidget(
      _harness(itemCount: 3, enabled: false, onLoadMore: () => loadMoreCalls++),
    );
    await tester.pump();
    expect(loadMoreCalls, 0);

    await tester.pumpWidget(
      _harness(
        itemCount: 100,
        enabled: false,
        onLoadMore: () => loadMoreCalls++,
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pump();
    expect(loadMoreCalls, 0);
  });

  testWidgets('a nested scrollable reaching its own end does not trigger', (
    tester,
  ) async {
    // Outer vertical list is long (no trigger at the top); the first row is a
    // short horizontal scrollable whose own extentAfter is 0 after layout.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfiniteScrollListener(
            enabled: true,
            onLoadMore: () => loadMoreCalls++,
            child: ListView(
              children: [
                SizedBox(
                  height: _itemHeight,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: const [Text('nested')],
                  ),
                ),
                for (var i = 0; i < 100; i++)
                  const SizedBox(height: _itemHeight),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(loadMoreCalls, 0);
  });

  group('LoadMoreFooter', () {
    // Expected strings come from the ARB (the oracle), not from the widget.
    final l10n = lookupAppLocalizations(const Locale('en'));

    PagedList<Object?> listWith({
      bool isLoadingMore = false,
      bool loadMoreFailed = false,
    }) => PagedList<Object?>(
      items: const [],
      nextCursor: 'cursor-2',
      hasMore: true,
      total: 40,
      isLoadingMore: isLoadingMore,
      loadMoreFailed: loadMoreFailed,
    );

    Widget footerHarness(PagedList<Object?> list, VoidCallback onRetry) {
      return MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: LoadMoreFooter(list: list, onRetry: onRetry),
        ),
      );
    }

    testWidgets('shows a labelled spinner while the next page loads', (
      tester,
    ) async {
      await tester.pumpWidget(
        footerHarness(listWith(isLoadingMore: true), () {}),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel(l10n.listLoadingMore), findsOneWidget);
      expect(find.text(l10n.errorRetry), findsNothing);
    });

    testWidgets('shows the failure message and a Retry that calls onRetry', (
      tester,
    ) async {
      var retryCalls = 0;
      await tester.pumpWidget(
        footerHarness(listWith(loadMoreFailed: true), () => retryCalls++),
      );

      expect(find.text(l10n.listLoadMoreFailed), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.text(l10n.errorRetry));
      await tester.pump();

      expect(retryCalls, 1);
    });

    testWidgets('renders nothing when idle', (tester) async {
      await tester.pumpWidget(footerHarness(listWith(), () {}));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text(l10n.listLoadMoreFailed), findsNothing);
      expect(find.text(l10n.errorRetry), findsNothing);
    });
  });
}
