import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:antigravity_client/constants/breakpoints.dart';
import 'package:antigravity_client/constants/pagination.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/cubits/reservations/owner/owner_reservation_cubit.dart';
import 'package:antigravity_client/layouts/app_navbar.dart';
import 'package:antigravity_client/layouts/container_body.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/utils/error_resolver.dart';
import 'package:antigravity_client/widgets/error_display.dart';
import 'package:antigravity_client/widgets/loading_indicator.dart';
import 'package:antigravity_client/widgets/owner/reservation_table.dart';
import 'package:antigravity_client/widgets/owner/reservation_table_mobile.dart';

/// The owner's main dashboard — shows all reservations for their restaurant.
///
/// Fetches reservations on mount. Supports:
/// - **Tabs:** Active (upcoming, soonest first) and History (newest first) —
///   each a server-filtered list that loads further pages on scroll. Tab
///   labels show the server's `total` per tab.
/// - **Search:** Server-side, by customer first name, last name or email,
///   applied to both tabs. Debounced so typing doesn't fire one request per
///   keystroke.
/// - **Responsive layout:** Search field sits to the right of the header on
///   tablet/desktop and spans full width below the title on phone.
/// Whether [state] belongs to a resolve (in progress, succeeded or failed).
/// The dashboard never rebuilds for these, so its lists stay on screen.
bool _isActionState(OwnerReservationState state) =>
    state is OwnerReservationActionInProgress ||
    state is OwnerReservationActionSuccess ||
    state is OwnerReservationActionFailure;

class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({super.key});

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  static const _searchDebounceDelay = Duration(milliseconds: 300);

  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<OwnerReservationCubit>();
    // The cubit is app-level and keeps its search term across navigation —
    // show that term so the field matches what the lists are filtered by.
    _searchController.text = cubit.searchTerm;
    cubit.fetchOwner();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Restarts the debounce timer; only the last keystroke within
  /// [_searchDebounceDelay] reaches the cubit.
  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final cubit = context.read<OwnerReservationCubit>();
    _searchDebounce = Timer(_searchDebounceDelay, () => cubit.setSearch(value));
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppNavbar(
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: BlocBuilder<OwnerReservationCubit, OwnerReservationState>(
              buildWhen: (_, current) => !_isActionState(current),
              builder: (context, state) {
                final l10n = AppLocalizations.of(context)!;
                // Server totals for the current search — not the number of
                // items loaded so far. No lists yet (loading or failed) → no
                // count: "(0)" would claim there are none.
                final loaded = state is OwnerReservationLoaded ? state : null;
                final activeLabel = loaded != null
                    ? l10n.ownerDashboardTabActive(loaded.upcoming.total)
                    : l10n.ownerDashboardTabActiveNoCount;
                final historyLabel = loaded != null
                    ? l10n.ownerDashboardTabHistory(loaded.history.total)
                    : l10n.ownerDashboardTabHistoryNoCount;

                return TabBar(
                  tabs: [
                    Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_today, size: 16),
                          const SizedBox(width: 6),
                          Text(activeLabel),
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
        body: BlocConsumer<OwnerReservationCubit, OwnerReservationState>(
          listenWhen: (_, current) =>
              current is OwnerReservationActionSuccess ||
              current is OwnerReservationActionFailure,
          listener: (context, state) {
            final message = switch (state) {
              OwnerReservationActionFailure(:final message, :final code) =>
                resolveErrorMessage(context, message: message, code: code),
              _ => AppLocalizations.of(context)!.ownerResolvedSnackbar,
            };
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(message)));
          },
          // A resolve never replaces the lists: its feedback is the SnackBar
          // above, and the cubit emits Loaded once it has reloaded.
          buildWhen: (_, current) => !_isActionState(current),
          builder: (context, state) {
            return switch (state) {
              OwnerReservationInitial() ||
              OwnerReservationLoading() => const LoadingIndicator(),
              // The header stays so the owner can still change the search
              // (e.g. a term that made the request fail) as well as retry.
              OwnerReservationFailure(:final message, :final code) =>
                _withHeader(
                  ErrorDisplay(
                    message: resolveErrorMessage(
                      context,
                      message: message,
                      code: code,
                    ),
                    onRetry: () =>
                        context.read<OwnerReservationCubit>().fetchOwner(),
                  ),
                ),
              OwnerReservationLoaded(:final upcoming, :final history) =>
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
    final isPhone = MediaQuery.sizeOf(context).width < Breakpoints.md;

    return _withHeader(
      TabBarView(
        children: [
          _buildTabContent(
            upcoming,
            view: ReservationView.upcoming,
            showActions: true,
            isPhone: isPhone,
          ),
          _buildTabContent(
            history,
            view: ReservationView.history,
            showActions: false,
            isPhone: isPhone,
          ),
        ],
      ),
    );
  }

  /// The title + search header above [body], which fills the remaining height.
  ///
  /// Loaded and Failure both use this, so the tree shape is the same and the
  /// search field keeps its focus when a search flips between the two.
  Widget _withHeader(Widget body) {
    return ContainerBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          Expanded(child: body),
        ],
      ),
    );
  }

  /// Title and search field: side by side on tablet/desktop, stacked on phone.
  Widget _buildHeader() {
    final isPhone = MediaQuery.sizeOf(context).width < Breakpoints.md;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: isPhone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTitleBlock(),
                const SizedBox(height: 12),
                _buildSearchField(),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: _buildTitleBlock()),
                const SizedBox(width: 16),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 280,
                      maxWidth: 360,
                    ),
                    child: _buildSearchField(),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTitleBlock() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.ownerDashboardTitle,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.ownerDashboardSubtitle,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      // The backend rejects a longer `search` with 400 — capping here stops
      // the owner from typing a term that can only end in an error view.
      maxLength: SearchLimits.maxLength,
      // No visible counter: returning null also removes the space it reserves.
      buildCounter:
          (_, {required currentLength, required isFocused, maxLength}) => null,
      decoration: InputDecoration(
        hintText: AppLocalizations.of(context)!.ownerDashboardSearchHint,
        prefixIcon: const Icon(Icons.search, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        isDense: true,
      ),
    );
  }

  Widget _buildTabContent(
    PagedList<ReservationModel> slice, {
    required ReservationView view,
    required bool showActions,
    required bool isPhone,
  }) {
    if (isPhone) {
      return ReservationTableMobile(
        reservations: slice,
        view: view,
        showActions: showActions,
      );
    }
    return ReservationTable(
      reservations: slice,
      view: view,
      showActions: showActions,
    );
  }
}
