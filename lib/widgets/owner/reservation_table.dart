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

/// Desktop/tablet table view of the owner's reservations.
///
/// Renders a [DataTable] with columns: Customer (name + email), Date, Time,
/// People, Status, and (optionally) Actions. [showActions] is false on the
/// History tab. Action buttons are shown only while the reservation's resolve
/// window is open ([ReservationModel.resolveWindowAt]) — "Arriving soon" before
/// it, "Auto-completing" after it — and are disabled while that row's resolve
/// is in flight ([ResolveActionsBuilder]).
///
/// Infinitely scrolled: nearing the end calls
/// [OwnerReservationCubit.loadMore] for [view]; a footer row shows the
/// loading spinner or a retry button.
class ReservationTable extends StatelessWidget {
  const ReservationTable({
    super.key,
    required this.reservations,
    required this.view,
    required this.showActions,
  });

  /// The tab's slice — server-filtered, server-sorted, server-searched.
  final PagedList<ReservationModel> reservations;

  /// Which tab this table renders — passed back to `loadMore`.
  final ReservationView view;
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (reservations.items.isEmpty) {
      return Center(
        child: Text(
          l10n.ownerDashboardNoReservations,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    final cubit = context.read<OwnerReservationCubit>();

    return InfiniteScrollListener(
      enabled: reservations.canLoadMore,
      onLoadMore: () => cubit.loadMore(view),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          // stretch keeps the DataTable at full width, as before the footer
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DataTable(
              columnSpacing: 20,
              horizontalMargin: 16,
              columns: [
                DataColumn(
                  label: SizedBox(
                    width: 160,
                    child: Text(l10n.ownerTableColumnCustomer),
                  ),
                ),
                DataColumn(
                  label: SizedBox(
                    width: 110,
                    child: Text(l10n.ownerTableColumnDate),
                  ),
                ),
                DataColumn(label: Text(l10n.ownerTableColumnTime)),
                DataColumn(label: Text(l10n.ownerTableColumnPeople)),
                DataColumn(label: Text(l10n.ownerTableColumnStatus)),
                if (showActions)
                  DataColumn(label: Text(l10n.ownerTableColumnActions)),
              ],
              rows: reservations.items
                  .map((r) => _buildRow(context, r))
                  .toList(),
            ),
            LoadMoreFooter(
              list: reservations,
              onRetry: () => cubit.loadMore(view),
            ),
          ],
        ),
      ),
    );
  }

  DataRow _buildRow(BuildContext context, ReservationModel reservation) {
    final l10n = AppLocalizations.of(context)!;
    final date = DateFormat.yMMMd().format(reservation.scheduledAt.toLocal());
    final time = DateFormat.Hm().format(reservation.scheduledAt.toLocal());
    final customerName = reservation.customer != null
        ? '${reservation.customer!.firstname} ${reservation.customer!.lastname}'
        : '—';
    final customerEmail = reservation.customer?.email ?? '';
    final mutedColor = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.55);
    final resolveWindow = reservation.resolveWindowAt(DateTime.now());

    return DataRow(
      cells: [
        // Customer — name (bold) + email (muted) stacked
        DataCell(
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                customerName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (customerEmail.isNotEmpty)
                Text(
                  customerEmail,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: mutedColor),
                ),
            ],
          ),
        ),

        // Date with calendar icon
        DataCell(
          Row(
            children: [
              Icon(Icons.calendar_today, size: 14, color: mutedColor),
              const SizedBox(width: 6),
              Flexible(child: Text(date)),
            ],
          ),
        ),

        // Time with clock icon
        DataCell(
          Row(
            children: [
              Icon(Icons.access_time, size: 14, color: mutedColor),
              const SizedBox(width: 6),
              Flexible(child: Text(time, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),

        // People with group icon
        DataCell(
          Row(
            children: [
              Icon(Icons.people, size: 14, color: mutedColor),
              const SizedBox(width: 6),
              Text('${reservation.people}'),
            ],
          ),
        ),

        DataCell(ReservationStatusBadge(status: reservation.status)),

        if (showActions)
          DataCell(
            resolveWindow == ResolveWindow.open
                ? ResolveActionsBuilder(
                    reservationId: reservation.id,
                    builder: (context, isResolving, resolve) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: l10n.ownerTableMarkCompleted,
                          child: IconButton(
                            onPressed: isResolving
                                ? null
                                : () => resolve(ReservationStatus.completed),
                            icon: const Icon(
                              Icons.check_circle_outline,
                              color: Colors.green,
                            ),
                          ),
                        ),
                        Tooltip(
                          message: l10n.ownerTableMarkNoShow,
                          child: IconButton(
                            onPressed: isResolving
                                ? null
                                : () => resolve(ReservationStatus.noShow),
                            icon: const Icon(
                              Icons.cancel_outlined,
                              color: Colors.red,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Text(
                    resolveWindow == ResolveWindow.notYet
                        ? l10n.ownerTableArrivingSoon
                        : l10n.ownerTableAutoCompleting,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontStyle: FontStyle.italic,
                      color: mutedColor,
                    ),
                  ),
          ),
      ],
    );
  }
}
