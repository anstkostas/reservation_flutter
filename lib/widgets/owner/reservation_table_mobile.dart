import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/constants/reservation_view.dart';
import 'package:antigravity_client/constants/resolve_window.dart';
import 'package:antigravity_client/cubits/reservations/owner/owner_reservation_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/widgets/infinite_scroll_listener.dart';
import 'package:antigravity_client/widgets/owner/resolve_actions_builder.dart';
import 'package:antigravity_client/widgets/reservations/reservation_status_badge.dart';

/// Mobile card list view of the owner's reservations.
///
/// Renders a [ListView] of cards. Each card shows customer name + email,
/// date, time, people (as icon chips), status badge, and — when [showActions]
/// is true and the resolve window is open ([ReservationModel.resolveWindowAt]) —
/// inline Complete / No-show buttons, disabled while that card's resolve is in
/// flight ([ResolveActionsBuilder]). "Arriving soon" shows before the window,
/// "Auto-completing" after it.
///
/// Infinitely scrolled: nearing the end calls
/// [OwnerReservationCubit.loadMore] for [view]; the last row shows the
/// loading spinner or a retry button.
class ReservationTableMobile extends StatelessWidget {
  const ReservationTableMobile({
    super.key,
    required this.reservations,
    required this.view,
    required this.showActions,
  });

  /// The tab's slice — server-filtered, server-sorted, server-searched.
  final PagedList<ReservationModel> reservations;

  /// Which tab this list renders — passed back to `loadMore`.
  final ReservationView view;
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final items = reservations.items;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.outline.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.ownerDashboardNoReservations,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final cubit = context.read<OwnerReservationCubit>();

    return InfiniteScrollListener(
      enabled: reservations.canLoadMore,
      onLoadMore: () => cubit.loadMore(view),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        // +1 for the load-more footer as the last row.
        itemCount: items.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index == items.length) {
            return LoadMoreFooter(
              list: reservations,
              onRetry: () => cubit.loadMore(view),
            );
          }
          return _buildCard(context, items[index]);
        },
      ),
    );
  }

  Widget _buildCard(BuildContext context, ReservationModel reservation) {
    final l10n = AppLocalizations.of(context)!;
    final date = DateFormat.yMMMd().format(reservation.scheduledAt.toLocal());
    final time = DateFormat.Hm().format(reservation.scheduledAt.toLocal());
    final customerName = reservation.customer != null
        ? '${reservation.customer!.firstname} ${reservation.customer!.lastname}'
        : '—';
    final customerEmail = reservation.customer?.email ?? '';
    final resolveWindow = reservation.resolveWindowAt(DateTime.now());

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: customer name + email | status badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customerName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (customerEmail.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          customerEmail,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: 0.6),
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ReservationStatusBadge(status: reservation.status),
              ],
            ),

            const SizedBox(height: 12),

            // Data chips — 2-column grid: date | time, then people full width
            Row(
              children: [
                Expanded(
                  child: _InfoChip(icon: Icons.calendar_today, label: date),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _InfoChip(icon: Icons.access_time, label: time),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _InfoChip(
              icon: Icons.people,
              label: l10n.ownerMobilePeopleLabel(reservation.people),
              fullWidth: true,
            ),

            // Actions
            if (showActions) ...[
              const SizedBox(height: 12),
              if (resolveWindow == ResolveWindow.open)
                ResolveActionsBuilder(
                  reservationId: reservation.id,
                  builder: (context, isResolving, resolve) => Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isResolving
                              ? null
                              : () => resolve(ReservationStatus.completed),
                          icon: const Icon(
                            Icons.check_circle_outline,
                            size: 16,
                            color: Colors.green,
                          ),
                          label: Text(
                            l10n.ownerMobileComplete,
                            style: const TextStyle(color: Colors.green),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.green),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isResolving
                              ? null
                              : () => resolve(ReservationStatus.noShow),
                          icon: const Icon(
                            Icons.cancel_outlined,
                            size: 16,
                            color: Colors.red,
                          ),
                          label: Text(
                            l10n.ownerMobileNoShow,
                            style: const TextStyle(color: Colors.red),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.red),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Center(
                  child: Text(
                    resolveWindow == ResolveWindow.notYet
                        ? l10n.ownerTableArrivingSoon
                        : l10n.ownerTableAutoCompleting,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontStyle: FontStyle.italic,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A small labelled chip used to display a single reservation data point.
///
/// Renders an icon + label inside a rounded container with a muted background,
/// matching the React mobile card's `bg-muted/50 rounded-md` info tiles.
class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    required this.label,
    this.fullWidth = false,
  });

  final IconData icon;
  final String label;

  /// When true the chip expands to fill its parent's width.
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
