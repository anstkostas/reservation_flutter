import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:antigravity_client/constants/breakpoints.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/cubits/reservations/customer/customer_reservation_cubit.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/utils/error_resolver.dart';
import 'package:antigravity_client/widgets/error_display.dart';
import 'package:antigravity_client/widgets/infinite_scroll_listener.dart';
import 'package:antigravity_client/widgets/loading_indicator.dart';
import 'package:antigravity_client/widgets/reservations/reservation_card.dart';
import 'package:antigravity_client/layouts/app_navbar.dart';
import 'package:antigravity_client/layouts/container_body.dart';
import 'package:antigravity_client/widgets/reservations/reservation_detail_sheet.dart';

/// Displays the authenticated customer's reservations in two tabs: Upcoming and History.
///
/// Calls [CustomerReservationCubit.fetchMine] on mount. Each tab is a separate
/// server-filtered, server-sorted list (Upcoming soonest first, History newest
/// first) that loads further pages on scroll; tab labels show the server's
/// `total` per tab. Mutations triggered from [ReservationDetailSheet]
/// automatically refresh both tabs.
class ReservationHistoryScreen extends StatefulWidget {
  const ReservationHistoryScreen({super.key});

  @override
  State<ReservationHistoryScreen> createState() =>
      _ReservationHistoryScreenState();
}

/// `buildWhen` for the list and tab counts: skips the `Action*` states.
///
/// The cubit is app-level, so a sheet's create / update / cancel goes through
/// the same stream. Those states only drive the sheets — the list behind them
/// must not change while an action runs or after it fails.
bool _rebuildsList(
  CustomerReservationState previous,
  CustomerReservationState current,
) =>
    current is! CustomerReservationActionInProgress &&
    current is! CustomerReservationActionSuccess &&
    current is! CustomerReservationActionFailure;

class _ReservationHistoryScreenState extends State<ReservationHistoryScreen> {
  @override
  void initState() {
    super.initState();
    context.read<CustomerReservationCubit>().fetchMine();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppNavbar(
          // Wrap in PreferredSize so BlocBuilder can provide dynamic tab counts.
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child:
                BlocBuilder<CustomerReservationCubit, CustomerReservationState>(
                  buildWhen: _rebuildsList,
                  builder: (context, state) {
                    final l10n = AppLocalizations.of(context)!;
                    // Server totals — not the number of items loaded so far.
                    // No lists yet (loading or failed) → no count: "(0)"
                    // would claim there are none.
                    final loaded = state is CustomerReservationLoaded
                        ? state
                        : null;
                    final upcomingLabel = loaded != null
                        ? l10n.reservationHistoryTabUpcoming(
                            loaded.upcoming.total,
                          )
                        : l10n.reservationHistoryTabUpcomingNoCount;
                    final historyLabel = loaded != null
                        ? l10n.reservationHistoryTabHistory(
                            loaded.history.total,
                          )
                        : l10n.reservationHistoryTabHistoryNoCount;
                    return TabBar(
                      tabs: [
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.calendar_today, size: 16),
                              const SizedBox(width: 6),
                              Text(upcomingLabel),
                            ],
                          ),
                        ),
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.history, size: 16),
                              const SizedBox(width: 6),
                              Text(historyLabel),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
          ),
        ),
        body: BlocConsumer<CustomerReservationCubit, CustomerReservationState>(
          listenWhen: (_, current) =>
              current is CustomerReservationActionSuccess,
          listener: (context, state) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  AppLocalizations.of(context)!.reservationUpdatedSnackbar,
                ),
              ),
            );
          },
          buildWhen: _rebuildsList,
          builder: (context, state) {
            return switch (state) {
              CustomerReservationInitial() ||
              CustomerReservationLoading() => const LoadingIndicator(),
              CustomerReservationFailure(:final message, :final code) =>
                ErrorDisplay(
                  message: resolveErrorMessage(
                    context,
                    message: message,
                    code: code,
                  ),
                  onRetry: () =>
                      context.read<CustomerReservationCubit>().fetchMine(),
                ),
              CustomerReservationLoaded(:final upcoming, :final history) =>
                _buildContent(upcoming: upcoming, history: history),
              // Action* states are filtered by buildWhen — never reached.
              _ => const SizedBox.shrink(),
            };
          },
        ),
      ),
    );
  }

  Widget _buildContent({
    required PagedList<ReservationModel> upcoming,
    required PagedList<ReservationModel> history,
  }) {
    final l10n = AppLocalizations.of(context)!;

    return ContainerBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.reservationHistoryTitle,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.reservationHistorySubtitle,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () => context.go('/restaurants'),
                  icon: const Icon(Icons.restaurant_menu, size: 16),
                  label: Text(l10n.reservationHistoryBookButton),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildGrid(
                  upcoming,
                  view: ReservationView.upcoming,
                  emptyMessage: l10n.reservationHistoryEmptyUpcomingTitle,
                  emptyDetail: l10n.reservationHistoryEmptyUpcomingDetail,
                ),
                _buildGrid(
                  history,
                  view: ReservationView.history,
                  emptyMessage: l10n.reservationHistoryEmptyPastTitle,
                  emptyDetail: l10n.reservationHistoryEmptyPastDetail,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(
    PagedList<ReservationModel> slice, {
    required ReservationView view,
    required String emptyMessage,
    required String emptyDetail,
  }) {
    final reservations = slice.items;
    if (reservations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.outline.withValues(alpha: 0.5),
                width: 2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.restaurant_menu,
                  size: 32,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 12),
                Text(
                  emptyMessage,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  emptyDetail,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final cubit = context.read<CustomerReservationCubit>();
    final footer = LoadMoreFooter(
      list: slice,
      onRetry: () => cubit.loadMore(view),
    );

    final size = MediaQuery.sizeOf(context);
    // Phone: list (natural card height); tablet/desktop: 2/3-column grid.
    if (size.width < Breakpoints.md) {
      return InfiniteScrollListener(
        enabled: slice.canLoadMore,
        onLoadMore: () => cubit.loadMore(view),
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          // +1 for the load-more footer as the last row.
          itemCount: reservations.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            if (index == reservations.length) return footer;
            return ReservationCard(
              reservation: reservations[index],
              onTap: () =>
                  ReservationDetailSheet.show(context, reservations[index]),
            );
          },
        ),
      );
    }

    final crossAxisCount = size.width < Breakpoints.lg ? 2 : 3;
    // CustomScrollView (not GridView) so the footer can span the full width
    // below the grid instead of occupying a grid cell.
    return InfiniteScrollListener(
      enabled: slice.canLoadMore,
      onLoadMore: () => cubit.loadMore(view),
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 3.0,
              ),
              itemCount: reservations.length,
              itemBuilder: (context, index) => ReservationCard(
                reservation: reservations[index],
                onTap: () =>
                    ReservationDetailSheet.show(context, reservations[index]),
              ),
            ),
          ),
          SliverToBoxAdapter(child: footer),
        ],
      ),
    );
  }
}
