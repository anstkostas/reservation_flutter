import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/cubits/reservations/owner/owner_reservation_cubit.dart';

/// Builds one reservation's resolve buttons (completed / no-show) and tells
/// them when that reservation's resolve is in flight.
///
/// Without this, a double tap sends a second resolve, which the backend
/// rejects as not active: the owner sees an error SnackBar for no reason.
/// The flag is per reservation, so other rows stay tappable, and it resets if
/// this position starts showing a different reservation. It clears when
/// [OwnerReservationCubit.resolve] settles, which is after the reload, so by
/// then the resolved row has usually left the list.
///
/// Usage: `onPressed: isResolving ? null : () => resolve(status)`.
class ResolveActionsBuilder extends StatefulWidget {
  const ResolveActionsBuilder({
    super.key,
    required this.reservationId,
    required this.builder,
  });

  /// The reservation the buttons resolve.
  final String reservationId;

  /// Builds the buttons. [isResolving] is true while this reservation's
  /// resolve runs; [resolve] starts one (ignored while one is running).
  final Widget Function(
    BuildContext context,
    bool isResolving,
    void Function(ReservationStatus status) resolve,
  )
  builder;

  @override
  State<ResolveActionsBuilder> createState() => _ResolveActionsBuilderState();
}

class _ResolveActionsBuilderState extends State<ResolveActionsBuilder> {
  bool _isResolving = false;

  @override
  void didUpdateWidget(covariant ResolveActionsBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Flutter matches this State by position, not by reservation (the table
    // and the mobile list have no keys). If the list changes mid-resolve
    // (e.g. a search), this position now shows another reservation, so the
    // flag must not carry over. The old resolve's `finally` then only clears
    // a flag that is already false.
    if (oldWidget.reservationId != widget.reservationId) {
      _isResolving = false;
    }
  }

  Future<void> _resolve(ReservationStatus status) async {
    // A second tap can land before the rebuild that disables the buttons.
    if (_isResolving) return;
    // Read before the await: the context may be gone when the resolve settles.
    final cubit = context.read<OwnerReservationCubit>();
    setState(() => _isResolving = true);
    try {
      // Failures don't throw here: the cubit turns them into
      // OwnerReservationActionFailure, which the dashboard shows.
      await cubit.resolve(id: widget.reservationId, status: status);
    } finally {
      if (mounted) setState(() => _isResolving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, _isResolving, _resolve);
  }
}
