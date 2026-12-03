import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations, GlobalCupertinoLocalizations;
import 'package:get_it/get_it.dart';

import 'package:antigravity_client/constants/supported_locale.dart';
import 'package:antigravity_client/cubits/auth/auth_bloc.dart';
import 'package:antigravity_client/cubits/locale/locale_cubit.dart';
import 'package:antigravity_client/cubits/reservations/customer/customer_reservation_cubit.dart';
import 'package:antigravity_client/cubits/reservations/owner/owner_reservation_cubit.dart';
import 'package:antigravity_client/cubits/restaurants/restaurant_list_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/repositories/repositories.dart';
import 'router.dart';
import 'theme.dart';

final _getIt = GetIt.instance;

/// Root widget — wires BLoC providers, GoRouter, and the responsive theme.
///
/// [AuthBloc] is provided via [BlocProvider.value] because it is a singleton
/// owned by [GetIt]. Using [BlocProvider.value] tells Flutter not to close the
/// bloc when this widget is removed — ownership stays with [GetIt], which keeps
/// the Dio 401 interceptor and the widget tree sharing the exact same instance.
///
/// App-level cubits are instantiated directly in [BlocProvider.create] — no
/// getIt registration needed since [BlocProvider] already provides a fresh
/// instance and nothing outside the widget tree depends on them.
class App extends StatelessWidget {
  const App({super.key, required this.localeCubit});

  final LocaleCubit localeCubit;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _getIt<AuthBloc>()),
        BlocProvider.value(value: localeCubit),
        BlocProvider(
          create: (_) => RestaurantListCubit(_getIt<RestaurantRepository>()),
        ),
        BlocProvider(
          create: (_) =>
              CustomerReservationCubit(_getIt<ReservationRepository>()),
        ),
        BlocProvider(
          create: (_) => OwnerReservationCubit(_getIt<ReservationRepository>()),
        ),
      ],
      // The app-level cubits outlive a session. On logout (manual or an expired
      // session) the reservation cubits are reset, so the next user to log in
      // inherits neither the previous user's lists nor the owner search term.
      // Coordinated here, not inside the cubits, so they never depend on
      // AuthBloc.
      child: BlocListener<AuthBloc, AuthState>(
        listenWhen: (_, current) => current is AuthUnauthenticated,
        listener: (context, _) {
          context.read<OwnerReservationCubit>().reset();
          context.read<CustomerReservationCubit>().reset();
        },
        // BlocBuilder must sit here — inside MultiBlocProvider's subtree — so
        // its context can reach LocaleCubit. App.build's own context is above
        // the provider, so context.watch<LocaleCubit>() would fail there.
        //
        // When LocaleCubit emits a new Locale (user switches language),
        // BlocBuilder rebuilds MaterialApp.router with the updated locale:
        // value. Without this, MaterialApp would only read the locale once at
        // startup and never update.
        child: BlocBuilder<LocaleCubit, Locale>(
          builder: (context, locale) {
            return MaterialApp.router(
              title: 'Antigravity',
              debugShowCheckedModeBanner: false,
              routerConfig: appRouter,
              locale: locale,

              /// INFO: builder is a special hook that wraps the entire navigator — it sits just
              /// above every route but just below MaterialApp itself. The child it
              /// receives is GoRouter's full navigator widget.
              // Responsive theme — reads screen size from MediaQuery and builds a
              // TextTheme with font sizes appropriate for the current layout tier.
              // Widgets consume Theme.of(context) as normal — no LayoutBuilder needed.
              builder: (context, child) {
                final size = MediaQuery.sizeOf(context);
                return Theme(data: AppTheme.themeData(size), child: child!);
              },

              localizationsDelegates: const [
                // Our generated delegate — teaches Flutter how to load app_en.arb
                // and app_el.arb for the active locale. Without this, any call to
                // AppLocalizations.of(context) in a widget would return null.
                AppLocalizations.delegate,
                // Flutter's own delegates — required for date/time pickers and
                // built-in widget labels (e.g. "OK", "Cancel") to be localised.
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              // Derived from SupportedLocale enum — add languages there, not here.
              supportedLocales: SupportedLocale.values
                  .map((e) => e.locale)
                  .toList(),
            );
          },
        ),
      ),
    );
  }
}
