/// Widget tests for [ReservationTable] — resolve buttons while a resolve runs.
///
/// Oracle: the root to-do list's issue "owner resolve buttons stay tappable
/// while a resolve runs" — a row's completed / no-show buttons are disabled until its resolve
/// settles, so a double tap can't send a second resolve; other rows stay
/// usable. React reference: `disabled={resolveMutation.isPending}`.
/// List change mid-resolve (oracle: the root to-do list's issue "resolve flag
/// can carry over to a different reservation's row"): the reservation that
/// moves into the resolving row's position gets enabled buttons.
/// Resolve window closed (oracle: auto-resolve-stale-reservations plan D10):
/// an active reservation more than 24h past shows "Auto-completing" and no
/// resolve buttons.
///
/// Not yet covered: the mobile cards ([ReservationTableMobile] uses the same
/// [ResolveActionsBuilder]), the "Arriving soon" text, empty state, infinite
/// scroll footer.
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/cubits/reservations/owner/owner_reservation_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/widgets/owner/reservation_table.dart';

class MockOwnerReservationCubit extends MockCubit<OwnerReservationState>
    implements OwnerReservationCubit {}

/// A past, still-active reservation inside the 24h resolve window: its resolve
/// buttons are shown. [age] defaults to 1h.
ReservationModel _pastReservation(
  String id, {
  Duration age = const Duration(hours: 1),
}) => ReservationModel(
  id: id,
  scheduledAt: DateTime.now().subtract(age),
  people: 2,
  status: ReservationStatus.active,
  restaurantId: 'restaurant-1',
  customerId: 'customer-$id',
  customer: UserSummary(
    id: 'customer-$id',
    firstname: 'Ada',
    lastname: 'Lovelace',
    email: '$id@test.com',
  ),
);

Widget _harness(OwnerReservationCubit cubit, List<ReservationModel> items) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body: BlocProvider<OwnerReservationCubit>.value(
        value: cubit,
        child: ReservationTable(
          reservations: PagedList(
            items: items,
            hasMore: false,
            total: items.length,
          ),
          view: ReservationView.upcoming,
          showActions: true,
        ),
      ),
    ),
  );
}

/// The [IconButton]s in table order: row 1 complete, row 1 no-show, row 2 …
List<IconButton> _resolveButtons(WidgetTester tester) =>
    tester.widgetList<IconButton>(find.byType(IconButton)).toList();

void main() {
  late MockOwnerReservationCubit cubit;
  late Completer<void> resolveCompleter;

  setUp(() => cubit = MockOwnerReservationCubit());

  setUpAll(() => registerFallbackValue(ReservationStatus.completed));

  Future<void> pumpTable(WidgetTester tester) async {
    // Created here, inside testWidgets' fake-async zone, not in setUp: a
    // Completer made in setUp lives in the real zone, so its completion runs on
    // the real event loop and tester.pump() never sees it.
    resolveCompleter = Completer<void>();
    when(
      () => cubit.resolve(
        id: any(named: 'id'),
        status: any(named: 'status'),
      ),
    ).thenAnswer((_) => resolveCompleter.future);
    // Desktop width: the DataTable's six columns overflow the default 800 px.
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _harness(cubit, [_pastReservation('r1'), _pastReservation('r2')]),
    );
  }

  testWidgets('a row\'s buttons are disabled while its resolve runs, and '
      'enabled again once it settles', (tester) async {
    await pumpTable(tester);

    await tester.tap(find.byType(IconButton).first);
    await tester.pump();

    final whileResolving = _resolveButtons(tester);
    expect(whileResolving[0].onPressed, isNull, reason: 'row 1 complete');
    expect(whileResolving[1].onPressed, isNull, reason: 'row 1 no-show');

    resolveCompleter.complete();
    await tester.pump();

    final afterSettle = _resolveButtons(tester);
    expect(afterSettle[0].onPressed, isNotNull);
    expect(afterSettle[1].onPressed, isNotNull);
  });

  testWidgets('a second tap during the resolve sends nothing', (tester) async {
    await pumpTable(tester);

    await tester.tap(find.byType(IconButton).first);
    await tester.pump();
    // Disabled buttons ignore taps; warnIfMissed off because nothing handles it.
    await tester.tap(find.byType(IconButton).at(1), warnIfMissed: false);
    await tester.pump();

    verify(
      () => cubit.resolve(id: 'r1', status: ReservationStatus.completed),
    ).called(1);
    verifyNever(
      () => cubit.resolve(id: 'r1', status: ReservationStatus.noShow),
    );
  });

  testWidgets('other rows stay tappable while one row resolves', (
    tester,
  ) async {
    await pumpTable(tester);

    await tester.tap(find.byType(IconButton).first);
    await tester.pump();

    final buttons = _resolveButtons(tester);
    expect(buttons[2].onPressed, isNotNull, reason: 'row 2 complete');
    expect(buttons[3].onPressed, isNotNull, reason: 'row 2 no-show');
  });

  testWidgets('a reservation that moves into a resolving row\'s position '
      'is not disabled', (tester) async {
    await pumpTable(tester);

    await tester.tap(find.byType(IconButton).first);
    await tester.pump();

    // The list changes mid-resolve (e.g. a search): r3 now sits in row 1.
    await tester.pumpWidget(
      _harness(cubit, [_pastReservation('r3'), _pastReservation('r2')]),
    );

    final afterListChange = _resolveButtons(tester);
    expect(afterListChange[0].onPressed, isNotNull, reason: 'r3 complete');
    expect(afterListChange[1].onPressed, isNotNull, reason: 'r3 no-show');

    // The old resolve settling must leave r3 enabled.
    resolveCompleter.complete();
    await tester.pump();

    final afterSettle = _resolveButtons(tester);
    expect(afterSettle[0].onPressed, isNotNull, reason: 'r3 complete');
    expect(afterSettle[1].onPressed, isNotNull, reason: 'r3 no-show');
  });

  testWidgets('a reservation past the 24h resolve window shows '
      'Auto-completing instead of resolve buttons', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _harness(cubit, [_pastReservation('r1', age: const Duration(hours: 25))]),
    );

    expect(find.text('Auto-completing'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });
}
