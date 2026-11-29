import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:antigravity_client/constants/breakpoints.dart';
import 'package:antigravity_client/cubits/locale/locale_cubit.dart';
import 'package:antigravity_client/cubits/restaurants/restaurant_list_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/utils/error_resolver.dart';
import 'package:antigravity_client/widgets/error_display.dart';
import 'package:antigravity_client/widgets/infinite_scroll_listener.dart';
import 'package:antigravity_client/widgets/loading_indicator.dart';
import 'package:antigravity_client/layouts/app_navbar.dart';
import 'package:antigravity_client/widgets/restaurants/restaurant_card.dart';

/// Displays restaurants in a responsive, infinitely scrolled grid.
///
/// Calls [RestaurantListCubit.fetchFirstPage] on mount and on locale change;
/// further pages load as the user nears the end of the grid.
class RestaurantListScreen extends StatefulWidget {
  const RestaurantListScreen({super.key});

  @override
  State<RestaurantListScreen> createState() => _RestaurantListScreenState();
}

class _RestaurantListScreenState extends State<RestaurantListScreen> {
  @override
  void initState() {
    super.initState();
    context.read<RestaurantListCubit>().fetchFirstPage();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppNavbar(),
      body: BlocListener<LocaleCubit, Locale>(
        listener: (context, locale) {
          // Descriptions are localised server-side (Accept-Language) — the
          // loaded pages are stale, so restart from the first page.
          context.read<RestaurantListCubit>().fetchFirstPage();
        },
        child: BlocBuilder<RestaurantListCubit, RestaurantListState>(
          builder: (context, state) {
            return switch (state) {
              RestaurantListInitial() ||
              RestaurantListLoading() => const LoadingIndicator(),
              RestaurantListFailure(:final message, :final code) =>
                ErrorDisplay(
                  message: resolveErrorMessage(
                    context,
                    message: message,
                    code: code,
                  ),
                  onRetry: () =>
                      context.read<RestaurantListCubit>().fetchFirstPage(),
                ),
              RestaurantListLoaded(:final restaurants)
                  when restaurants.items.isEmpty =>
                Center(
                  child: Text(
                    AppLocalizations.of(context)!.restaurantListEmpty,
                  ),
                ),
              RestaurantListLoaded(:final restaurants) => _buildContent(
                restaurants,
              ),
            };
          },
        ),
      ),
    );
  }

  Widget _buildContent(PagedList<RestaurantModel> restaurants) {
    final cubit = context.read<RestaurantListCubit>();
    final width = MediaQuery.sizeOf(context).width;
    // Same centering thresholds as ContainerBody — translates the max-width
    // constraint into symmetric padding so the scrollbar can stay full-width.
    final maxWidth = width >= Breakpoints.lg
        ? Breakpoints.xxl
        : width >= Breakpoints.md
        ? Breakpoints.md
        : double.infinity;
    final hPadding = maxWidth.isFinite
        ? ((width - maxWidth) / 2).clamp(0.0, double.infinity) + 16.0
        : 16.0;

    return InfiniteScrollListener(
      enabled: restaurants.canLoadMore,
      onLoadMore: cubit.loadMore,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hPadding, 24, hPadding, 8),
            sliver: SliverToBoxAdapter(
              child: Text(
                AppLocalizations.of(context)!.restaurantListTitle,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: hPadding, vertical: 16),
            sliver: _buildGrid(restaurants.items),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hPadding, 0, hPadding, 16),
            sliver: SliverToBoxAdapter(
              child: LoadMoreFooter(list: restaurants, onRetry: cubit.loadMore),
            ),
          ),
        ],
      ),
    );
  }

  SliverGrid _buildGrid(List<RestaurantModel> restaurants) {
    final size = MediaQuery.sizeOf(context);
    // Width-only breakpoints — mirrors React's md/lg/2xl grid-cols thresholds.
    // layoutOf (shortestSide-based) is intentionally not used here: on web,
    // a narrow browser window height would misclassify tablet widths as phone.
    final crossAxisCount = Breakpoints.is2xl(size)
        ? 4
        : Breakpoints.isDesktop(size)
        ? 3
        : size.width >= Breakpoints.md
        ? 2
        : 1;
    // Matches React's gap-6 (24px) below lg and lg:gap-12 (48px) at lg+.
    final gap = Breakpoints.isDesktop(size) ? 48.0 : 24.0;

    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: gap,
        crossAxisSpacing: gap,
        mainAxisExtent: 362,
      ),
      itemCount: restaurants.length,
      itemBuilder: (context, index) => RestaurantCard(
        restaurant: restaurants[index],
        onTap: () => context.go('/restaurants/${restaurants[index].id}'),
      ),
    );
  }
}
