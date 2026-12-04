import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import 'package:antigravity_client/constants/breakpoints.dart';
import 'package:antigravity_client/constants/supported_locale.dart';
import 'package:antigravity_client/constants/user_role.dart';
import 'package:antigravity_client/cubits/auth/auth_bloc.dart';
import 'package:antigravity_client/cubits/locale/locale_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/layouts/container_body.dart';
import 'package:antigravity_client/models/models.dart';

/// Global navigation bar — mirrors the React web client layout.
///
/// Structure:
/// - Left: app logo — tappable, navigates to /
/// - Centre: Restaurants link — active-state highlight when on /restaurants
/// - Right: user avatar + dropdown (authenticated) or Log-in button (unauthenticated)
///
/// Below [Breakpoints.md] the centre link would overflow, so it moves into a
/// menu button on the left, followed by the logo — mirrors React's
/// `NavbarSheet` (`md:hidden`). Unlike React, the logo stays in the bar
/// instead of inside the menu, so home is one tap away.
///
/// The Log-in button is hidden on /login to avoid redundancy.
class AppNavbar extends StatelessWidget implements PreferredSizeWidget {
  const AppNavbar({super.key, this.bottom});

  /// Optional widget shown below the toolbar (e.g. a [TabBar]).
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      // Only rebuild when auth status changes or the authenticated user changes.
      buildWhen: (prev, curr) =>
          prev.runtimeType != curr.runtimeType ||
          (prev is AuthAuthenticated &&
              curr is AuthAuthenticated &&
              prev.user != curr.user),
      builder: (context, authState) {
        final user = authState is AuthAuthenticated ? authState.user : null;
        final location = GoRouterState.of(context).matchedLocation;
        final isLoginPage = location == '/login';
        final isPhone = MediaQuery.sizeOf(context).width < Breakpoints.md;
        final rightGroup = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _LanguageMenuButton(),
            const SizedBox(width: 4),
            if (user != null)
              _UserMenuButton(user: user)
            else if (!isLoginPage)
              TextButton(
                onPressed: () => context.go('/login'),
                child: Text(AppLocalizations.of(context)!.navLogIn),
              ),
          ],
        );

        return AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: 0,
          titleSpacing: 0,
          // scrolledUnderElevation gives a subtle visual separator when content
          // scrolls under the bar — Flutter-native alternative to border-b.
          scrolledUnderElevation: 1,
          bottom: bottom,
          title: ContainerBody(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 8,
                children: [
                  if (isPhone) ...[
                    // Logo stays visible on phone — it is the only route back
                    // to /. React hides it here but shows it in its sheet.
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [_NavMenuButton(), _LogoButton()],
                    ),
                    rightGroup,
                  ] else ...[
                    // Equal flex on both sides keeps the link at the screen
                    // center, whatever the side groups' widths.
                    const Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _LogoButton(),
                      ),
                    ),
                    const _RestaurantsLink(),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: rightGroup,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LogoButton extends StatelessWidget {
  const _LogoButton();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.go('/'),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SvgPicture.asset('assets/logo.svg', width: 28, height: 28),
      ),
    );
  }
}

class _RestaurantsLink extends StatelessWidget {
  const _RestaurantsLink();

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final isActive = location.startsWith('/restaurants');

    return TextButton.icon(
      onPressed: () => context.go('/restaurants'),
      icon: const Icon(Icons.restaurant_menu, size: 18),
      label: Text(AppLocalizations.of(context)!.navRestaurants),
      style: TextButton.styleFrom(
        foregroundColor: isActive
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
      ),
    );
  }
}

/// Phone-width stand-in for the centre links: a menu button listing them.
class _NavMenuButton extends StatelessWidget {
  const _NavMenuButton();

  @override
  Widget build(BuildContext context) {
    // Same active rule as _RestaurantsLink, so phone and wide layouts agree.
    final isRestaurantsActive = GoRouterState.of(
      context,
    ).matchedLocation.startsWith('/restaurants');
    final itemColor = isRestaurantsActive
        ? Theme.of(context).colorScheme.primary
        : null;

    return PopupMenuButton<String>(
      tooltip: AppLocalizations.of(context)!.navMenuTooltip,
      offset: const Offset(0, 44),
      color: Theme.of(context).colorScheme.surface,
      icon: const Icon(Icons.menu),
      onSelected: (route) => context.go(route),
      itemBuilder: (menuContext) => [
        PopupMenuItem<String>(
          value: '/restaurants',
          child: Row(
            children: [
              Icon(Icons.restaurant_menu, size: 18, color: itemColor),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(menuContext)!.navRestaurants,
                style: TextStyle(color: itemColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Language selector — flag emoji dropdown, no label.
///
/// Reads the active locale from [LocaleCubit] and rebuilds when it changes.
/// To add a new language, add an entry to [SupportedLocale] — no changes needed here.
class _LanguageMenuButton extends StatelessWidget {
  const _LanguageMenuButton();

  @override
  Widget build(BuildContext context) {
    final currentLocale = context.watch<LocaleCubit>().state;
    final current = SupportedLocale.fromLocale(currentLocale);

    return PopupMenuButton<Locale>(
      offset: const Offset(0, 44),
      tooltip: '', // suppress default tooltip on flag button
      color: Theme.of(context).colorScheme.surface,
      onSelected: (locale) => context.read<LocaleCubit>().setLocale(locale),
      itemBuilder: (_) => SupportedLocale.values
          .map(
            (entry) => PopupMenuItem<Locale>(
              value: entry.locale,
              child: Row(
                children: [
                  Text(entry.flag, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Text(entry.displayName),
                ],
              ),
            ),
          )
          .toList(),
      child: Text(current.flag, style: const TextStyle(fontSize: 22)),
    );
  }
}

class _UserMenuButton extends StatelessWidget {
  const _UserMenuButton({required this.user});

  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final initial = user.firstname.isNotEmpty
        ? user.firstname[0].toUpperCase()
        : '?';

    final colorScheme = Theme.of(context).colorScheme;
    final iconSize = Breakpoints.isDesktop(MediaQuery.sizeOf(context))
        ? 18.0
        : 16.0;

    return PopupMenuButton<String>(
      offset: const Offset(0, 44),
      constraints: const BoxConstraints(minWidth: 224),
      // Match app background — prevents the elevated surfaceContainer default
      color: colorScheme.surface,
      onSelected: (value) {
        if (value == 'nav') {
          context.go(
            user.role == UserRole.owner ? '/owner/dashboard' : '/reservations',
          );
        } else if (value == 'myRestaurant') {
          context.go('/owner/my-restaurant');
        } else if (value == 'logout') {
          context.read<AuthBloc>().add(const AuthLogoutRequested());
        }
      },
      itemBuilder: (menuContext) => [
        // User info header — non-interactive
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${user.firstname} ${user.lastname}',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                user.email,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                user.role.name.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'nav',
          child: Row(
            children: [
              Icon(
                user.role == UserRole.owner
                    ? Icons.dashboard
                    : Icons.calendar_today,
                size: iconSize,
              ),
              const SizedBox(width: 8),
              Text(
                user.role == UserRole.owner
                    ? AppLocalizations.of(menuContext)!.navDashboard
                    : AppLocalizations.of(menuContext)!.navReservations,
              ),
            ],
          ),
        ),
        if (user.role == UserRole.owner)
          PopupMenuItem<String>(
            value: 'myRestaurant',
            child: Row(
              children: [
                Icon(Icons.store, size: iconSize),
                const SizedBox(width: 8),
                Text(AppLocalizations.of(menuContext)!.navMyRestaurant),
              ],
            ),
          ),
        PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout, size: iconSize, color: colorScheme.error),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(menuContext)!.navLogout,
                style: TextStyle(color: colorScheme.error),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          // Matches Shadcn AvatarFallback: bg-muted + border border-primary/20
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
          ),
        ),
        child: Center(
          child: Text(
            initial,
            style: TextStyle(
              // Matches Shadcn text-muted-foreground
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
