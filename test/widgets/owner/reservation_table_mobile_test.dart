/// Widget tests for [ReservationTableMobile] — what each card shows in place of
/// the resolve actions, depending on the owner resolve window.
///
/// Oracle: auto-resolve-stale-reservations plan D4/D10 — buttons only inside
/// `[scheduledAt, scheduledAt + 24h)`; before it "Arriving soon", after it
/// "Auto-completing". Strings from the English ARB. History tab
/// (`showActions: false`) shows neither buttons nor labels.
///
/// Not yet covered: buttons disabled while a resolve runs (covered for the
/// desktop table, same [ResolveActionsBuilder]), empty state, infinite scroll
/// footer.
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/cubits/reservations/owner/owner_reservation_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/widgets/owner/reservation_table_mobile.dart';

class MockOwnerReservationCubit extends MockCubit<OwnerReservationState>
    implements OwnerReservationCubit {}

/// An active reservation scheduled [fromNow] relative to now (negative = past).
ReservationModel _activeReservation(Duration fromNow) => ReservationModel(
  id: 'r1',
  scheduledAt: DateTime.now().add(fromNow),
  people: 2,
  status: ReservationStatus.active,
  restaurantId: 'restaurant-1',
  customerId: 'customer-1',
  customer: const UserSummary(
    id: 'customer-1',
    firstname: 'Ada',
    lastname: 'Lovelace',
    email: 'ada@test.com',
  ),
);

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  Future<void> pumpCards(
    WidgetTester tester,
    ReservationModel reservation, {
    bool showActions = true,
  }) async {
    // The cards don't read the screen width (the dashboard picks mobile vs
    // desktop). Wider than a phone because the test font draws every glyph as
    // a full square, so the date chip overflows 390 px here but not in the app.
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: BlocProvider<OwnerReservationCubit>.value(
            value: MockOwnerReservationCubit(),
            child: ReservationTableMobile(
              reservations: PagedList(
                items: [reservation],
                hasMore: false,
                total: 1,
              ),
              view: ReservationView.upcoming,
              showActions: showActions,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('future reservation: "Arriving soon", no buttons', (
    tester,
  ) async {
    await pumpCards(tester, _activeReservation(const Duration(hours: 3)));

    expect(find.text(l10n.ownerTableArrivingSoon), findsOneWidget);
    expect(find.text(l10n.ownerTableAutoCompleting), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('reservation 1h past: Complete + No-show, no label', (
    tester,
  ) async {
    await pumpCards(tester, _activeReservation(const Duration(hours: -1)));

    expect(find.text(l10n.ownerMobileComplete), findsOneWidget);
    expect(find.text(l10n.ownerMobileNoShow), findsOneWidget);
    expect(find.text(l10n.ownerTableArrivingSoon), findsNothing);
    expect(find.text(l10n.ownerTableAutoCompleting), findsNothing);
  });

  testWidgets('reservation 25h past: "Auto-completing", no buttons', (
    tester,
  ) async {
    await pumpCards(tester, _activeReservation(const Duration(hours: -25)));

    expect(find.text(l10n.ownerTableAutoCompleting), findsOneWidget);
    expect(find.text(l10n.ownerTableArrivingSoon), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('History tab: no buttons and no label', (tester) async {
    await pumpCards(
      tester,
      _activeReservation(const Duration(hours: -25)),
      showActions: false,
    );

    expect(find.text(l10n.ownerTableAutoCompleting), findsNothing);
    expect(find.text(l10n.ownerTableArrivingSoon), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });
}
