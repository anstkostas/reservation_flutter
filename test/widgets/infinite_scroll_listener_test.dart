/// Widget tests for [InfiniteScrollListener].
///
/// Oracle: cursor-pagination plan §Phase 3 (3.4 + 3.6) — load more when the
/// scrollable is within 300 px of its end; a first page that doesn't fill the
/// viewport must trigger after layout (no user scroll); `enabled: false` never
/// triggers. The nested-scrollable case comes from the widget's dartdoc.
///
/// Default test surface is 800×600, so a 600 px tall list viewport.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
}
