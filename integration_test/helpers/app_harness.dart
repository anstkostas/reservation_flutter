import 'package:flutter/widgets.dart' show Element, ModalRoute;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:antigravity_client/app/app.dart';
import 'package:antigravity_client/app/router.dart';
import 'package:antigravity_client/cubits/auth/auth_bloc.dart';
import 'package:antigravity_client/cubits/locale/locale_cubit.dart';
import 'package:antigravity_client/cubits/restaurants/owner_restaurant_cubit.dart';
import 'package:antigravity_client/cubits/restaurants/restaurant_detail_cubit.dart';
import 'package:antigravity_client/cubits/restaurants/unowned_restaurant_cubit.dart';
import 'package:antigravity_client/repositories/auth_repository.dart';
import 'package:antigravity_client/repositories/reservation_repository.dart';
import 'package:antigravity_client/repositories/restaurant_repository.dart';

import 'mock_repositories.dart';

/// True when [element] is in the top route of its navigator and that route's
/// transition has finished — or is not inside a route at all (a SnackBar lives
/// in the app-level ScaffoldMessenger, above the Navigator).
///
/// `isCurrent` matters after a push: the covered route still matches finders
/// until the new route's animation ends, and its own animation completed long
/// ago — so "animation completed" alone would accept the stale match.
bool _isInSettledRoute(Element element) {
  final route = ModalRoute.of(element);
  if (route == null) return true;
  return route.isCurrent && (route.animation?.isCompleted ?? true);
}

/// Pumps [tester] in fixed [step] increments until [finder] matches a widget
/// in the current route, with that route's transition finished. Throws if
/// that does not happen within [maxTries] steps.
///
/// Waiting for the transition matters in the live (macOS) binding: frames are
/// real time, so a widget can be found — and [pumpAndSettle] can return —
/// while the previous route is still onstage, and a tap or count assertion
/// then sees both routes.
///
/// Use instead of [pumpAndSettle] whenever a continuous animation
/// (e.g. CircularProgressIndicator) would prevent pumpAndSettle from settling.
///
/// Conversely, [pumpAndSettle] is safe even when a path passes *through* a
/// spinner, as long as the terminal state has no continuous animation and the
/// awaited work resolves immediately — the transient spinner is left before
/// settle. That is why the submit success/error flows can settle directly
/// after tapping, while the initial load (which ends on a spinner until data
/// arrives) must use [pumpUntilFound].
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration step = const Duration(milliseconds: 100),
  int maxTries = 50,
}) async {
  for (int i = 0; i < maxTries; i++) {
    await tester.pump(step);
    if (finder.evaluate().any(_isInSettledRoute)) return;
  }
  final elapsedMs = maxTries * step.inMilliseconds;
  throw Exception(
    finder.evaluate().isEmpty
        ? 'pumpUntilFound: widget not found after ${elapsedMs}ms'
        : 'pumpUntilFound: widget found, but its route was not current and '
              'settled after ${elapsedMs}ms',
  );
}

/// Pumps [tester] in fixed [step] increments until [finder] matches exactly
/// [count] widgets. Throws if the count is not reached within [maxTries] steps.
///
/// Use after a pop or a go() that replaces the route: the outgoing route stays
/// onstage — still matched by finders — until its exit transition ends, so
/// "gone" (count 0) or "back to one" only holds once the transition is over.
/// [pumpUntilFound] cannot express that: after a pop, the revealed route is
/// current and settled immediately, while the outgoing one is still visible.
Future<void> pumpUntilCount(
  WidgetTester tester,
  Finder finder,
  int count, {
  Duration step = const Duration(milliseconds: 100),
  int maxTries = 50,
}) async {
  for (int i = 0; i < maxTries; i++) {
    await tester.pump(step);
    if (finder.evaluate().length == count) return;
  }
  throw Exception(
    'pumpUntilCount: expected $count, found ${finder.evaluate().length} '
    'after ${maxTries * step.inMilliseconds}ms',
  );
}

/// Boots the app for integration tests with mock
/// repositories injected via GetIt.
/// Stubs on [authRepo], [reservationRepo],
/// and [restaurantRepo] must be
/// configured by the caller **before** calling this function
///  — the app settles fully (including the initial auth check)
/// inside [pumpAndSettle]. Resets GetIt on every call so test
/// registrations never bleed across tests.
Future<void> pumpApp(
  WidgetTester tester, {
  required MockAuthRepository authRepo,
  required MockReservationRepository reservationRepo,
  required MockRestaurantRepository restaurantRepo,
}) async {
  await dotenv.load();
  await initializeDateFormatting('el');

  await GetIt.instance.reset();

  GetIt.instance.registerSingleton<AuthRepository>(authRepo);
  GetIt.instance.registerSingleton<ReservationRepository>(reservationRepo);
  GetIt.instance.registerSingleton<RestaurantRepository>(restaurantRepo);

  // AuthBloc singleton — shared between MultiBlocProvider and the Dio 401 interceptor.
  GetIt.instance.registerLazySingleton<AuthBloc>(
    () => AuthBloc(GetIt.instance<AuthRepository>()),
  );

  // Route-scoped cubits — factories so the router gets a fresh instance per
  // navigation, matching the production registration in service_locator.dart.
  GetIt.instance.registerFactory<RestaurantDetailCubit>(
    () => RestaurantDetailCubit(GetIt.instance<RestaurantRepository>()),
  );
  GetIt.instance.registerFactory<UnownedRestaurantCubit>(
    () => UnownedRestaurantCubit(GetIt.instance<RestaurantRepository>()),
  );
  GetIt.instance.registerFactory<OwnerRestaurantCubit>(
    () => OwnerRestaurantCubit(GetIt.instance<RestaurantRepository>()),
  );

  final localeCubit = LocaleCubit();
  await tester.pumpWidget(App(localeCubit: localeCubit));
  // Mirror main.dart: dispatch the startup auth check so AuthBloc leaves
  // AuthInitial and the router evaluates its redirect guard.
  GetIt.instance<AuthBloc>().add(const AuthCheckRequested());
  // Let the (mocked) auth check resolve before refreshing the router.
  await tester.pump(const Duration(milliseconds: 100));
  // Force router redirect re-evaluation — appRouter is a global bound to the
  // FIRST AuthBloc's stream, so after GetIt.reset() it never hears about the new
  // bloc. This must run before pumpAndSettle: the router is still on /loading
  // (spinner), which never settles until the redirect fires.
  appRouter.refresh();
  await tester.pumpAndSettle();
}
