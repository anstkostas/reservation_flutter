/// Widget tests for [AppNavbar] — narrow-width collapse.
///
/// Oracle: the root to-do list's issue "navbar overflows on narrow widths" —
/// below `Breakpoints.md` (768, CLAUDE.md §Responsive Layout) the navbar must
/// not overflow and its links collapse into a menu, mirroring React's
/// `NavbarSheet` (`md:hidden`). Strings from the English ARB.
///
/// A RenderFlex overflow is reported as a test failure, so pumping at phone
/// width is itself the overflow check.
///
/// Phone logo — commit 78ffd6a / [AppNavbar] dartdoc: unlike React, the logo
/// stays in the bar right after the menu button, so home is one tap away.
///
/// Centering — the root to-do list's issue "navbar Restaurants link isn't
/// centered on the screen": on tablet/desktop the link sits at the screen's
/// horizontal center, whatever the side groups' widths (React parity).
///
/// Not yet covered: user menu items, language menu, Log-in button hidden on
/// /login, active-link highlight.
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'package:antigravity_client/cubits/auth/auth_bloc.dart';
import 'package:antigravity_client/cubits/locale/locale_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/layouts/app_navbar.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockLocaleCubit extends MockCubit<Locale> implements LocaleCubit {}

const _phoneSize = Size(360, 700);
const _desktopSize = Size(1280, 800);

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  late MockAuthBloc authBloc;
  late MockLocaleCubit localeCubit;

  setUp(() {
    authBloc = MockAuthBloc();
    localeCubit = MockLocaleCubit();
    when(() => authBloc.state).thenReturn(const AuthUnauthenticated());
    when(() => localeCubit.state).thenReturn(const Locale('en'));
  });

  /// Pumps a two-route app (home + /restaurants), both using [AppNavbar].
  Future<void> pumpNavbar(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Widget page(String body) =>
        Scaffold(appBar: const AppNavbar(), body: Text(body));
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => page('home page')),
        GoRoute(
          path: '/restaurants',
          builder: (_, _) => page('restaurants page'),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: authBloc),
          BlocProvider<LocaleCubit>.value(value: localeCubit),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('phone width: no overflow, links collapse into the menu', (
    tester,
  ) async {
    await pumpNavbar(tester, _phoneSize);

    expect(find.byTooltip(l10n.navMenuTooltip), findsOneWidget);
    expect(find.text(l10n.navRestaurants), findsNothing);
    // Logo stays visible on phone, after the menu button (only route back to /).
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(
      tester.getCenter(find.byType(SvgPicture)).dx,
      greaterThan(tester.getCenter(find.byTooltip(l10n.navMenuTooltip)).dx),
    );
  });

  testWidgets('phone width: the menu\'s Restaurants item navigates', (
    tester,
  ) async {
    await pumpNavbar(tester, _phoneSize);

    await tester.tap(find.byTooltip(l10n.navMenuTooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.navRestaurants));
    await tester.pumpAndSettle();

    expect(find.text('restaurants page'), findsOneWidget);
  });

  testWidgets('desktop width: centre link shown, no menu button', (
    tester,
  ) async {
    await pumpNavbar(tester, _desktopSize);

    expect(find.text(l10n.navRestaurants), findsOneWidget);
    expect(find.byTooltip(l10n.navMenuTooltip), findsNothing);
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('desktop width: the Restaurants link is centered on the screen', (
    tester,
  ) async {
    // Logged out: the right group (flag + Log in) is wider than the logo, so
    // spacing the three items evenly would push the link off-center.
    await pumpNavbar(tester, _desktopSize);

    final linkButton = find.ancestor(
      of: find.text(l10n.navRestaurants),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    expect(
      tester.getCenter(linkButton.first).dx,
      moreOrLessEquals(_desktopSize.width / 2, epsilon: 0.5),
    );
  });
}
