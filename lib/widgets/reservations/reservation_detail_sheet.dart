import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:intl/intl.dart';

import 'package:antigravity_client/constants/breakpoints.dart';
import 'package:antigravity_client/constants/reservation_rules.dart';
import 'package:antigravity_client/constants/reservation_status.dart';
import 'package:antigravity_client/cubits/reservations/customer/customer_reservation_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/models/models.dart';
import 'package:antigravity_client/utils/error_resolver.dart';
import 'package:antigravity_client/utils/validators.dart';
import 'package:antigravity_client/widgets/app_text_field.dart';
import 'reservation_status_badge.dart';

/// Sheet showing full reservation details with optional inline editing.
///
/// Opened via [ReservationDetailSheet.show]. Active reservations show Edit
/// and Cancel actions. Edit mode shows a pre-filled form; saving dispatches
/// [CustomerReservationCubit.update]. Cancel requires confirmation.
///
/// Closes automatically on [CustomerReservationActionSuccess].
///
/// Failures are shown inline above the action buttons, not in a SnackBar —
/// a SnackBar renders on the page Scaffold beneath this modal and is hidden.
class ReservationDetailSheet extends StatefulWidget {
  const ReservationDetailSheet({super.key, required this.reservation});

  final ReservationModel reservation;

  /// Opens the sheet adaptively based on screen size.
  static void show(BuildContext context, ReservationModel reservation) {
    if (MediaQuery.sizeOf(context).width < Breakpoints.md) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ReservationDetailSheet(reservation: reservation),
      );
    } else {
      showDialog(
        context: context,
        builder: (_) => Dialog(
          child: SizedBox(
            width: 480,
            child: ReservationDetailSheet(reservation: reservation),
          ),
        ),
      );
    }
  }

  @override
  State<ReservationDetailSheet> createState() => _ReservationDetailSheetState();
}

class _ReservationDetailSheetState extends State<ReservationDetailSheet> {
  final _formKey = GlobalKey<FormBuilderState>();
  bool _isEditing = false;

  // Local, not read from the cubit state: the cubit is app-level, so a
  // failure from an earlier action would otherwise show when the sheet reopens.
  String? _submitError;

  void _setEditing(bool isEditing) {
    setState(() {
      _isEditing = isEditing;
      _submitError = null;
    });
  }

  void _onSave() {
    setState(() => _submitError = null);
    if (!(_formKey.currentState?.saveAndValidate() ?? false)) return;
    final values = _formKey.currentState!.value;

    final scheduledAt = _combineDateAndTime(
      values['date'] as DateTime,
      values['time'] as DateTime,
    );
    final people = int.parse(values['people'] as String);

    context.read<CustomerReservationCubit>().update(
      id: widget.reservation.id,
      // Sent only when it changed: the backend runs the lead-time, 4-hour and
      // capacity checks whenever scheduledAt is present, so a guests-only edit
      // close to the slot would otherwise be rejected.
      scheduledAt: _isOriginalTime(scheduledAt, widget.reservation.scheduledAt)
          ? null
          : scheduledAt,
      // Always sent, so the request is never empty (the backend requires at
      // least one field). An unchanged count triggers no backend checks.
      people: people,
    );
  }

  void _onCancelConfirmation(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Capture the cubit before the dialog opens — the dialog's builder
    // context is a new route and may not inherit BlocProvider.
    final cubit = context.read<CustomerReservationCubit>();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.reservationCancelDialogTitle),
        content: Text(l10n.reservationCancelDialogContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.reservationCancelDialogKeep),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              setState(() => _submitError = null);
              cubit.cancel(widget.reservation.id);
            },
            child: Text(
              l10n.reservationCancelDialogConfirm,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CustomerReservationCubit, CustomerReservationState>(
      listener: (context, state) {
        if (state is CustomerReservationActionSuccess) {
          Navigator.of(context).pop();
        }
        if (state is CustomerReservationActionFailure) {
          setState(
            () => _submitError = resolveErrorMessage(
              context,
              message: state.message,
              code: state.code,
            ),
          );
        }
      },
      builder: (context, state) {
        final isLoading = state is CustomerReservationActionInProgress;
        return Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: 24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: _isEditing
              ? _EditForm(
                  formKey: _formKey,
                  reservation: widget.reservation,
                  isLoading: isLoading,
                  errorText: _submitError,
                  onSave: _onSave,
                  onDiscard: () => _setEditing(false),
                )
              : _ViewMode(
                  reservation: widget.reservation,
                  isLoading: isLoading,
                  errorText: _submitError,
                  onEdit: () => _setEditing(true),
                  onCancel: () => _onCancelConfirmation(context),
                ),
        );
      },
    );
  }
}

/// View mode — shows reservation details with Edit and Cancel actions.
class _ViewMode extends StatelessWidget {
  const _ViewMode({
    required this.reservation,
    required this.isLoading,
    required this.errorText,
    required this.onEdit,
    required this.onCancel,
  });

  final ReservationModel reservation;
  final bool isLoading;
  final String? errorText;
  final VoidCallback onEdit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final date = DateFormat.yMMMd().format(reservation.scheduledAt.toLocal());
    final time = DateFormat.Hm().format(reservation.scheduledAt.toLocal());
    final guestLabel = reservation.people == 1
        ? l10n.reservationDetailGuestSingular
        : l10n.reservationDetailGuestPlural(reservation.people);
    final isActive = reservation.status == ReservationStatus.active;
    // A past active reservation can't be rescheduled — only canceled.
    final isPast = reservation.scheduledAt.isBefore(DateTime.now());

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                reservation.restaurantName ??
                    l10n.reservationDetailRestaurantFallback,
                style: Theme.of(context).textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ReservationStatusBadge(status: reservation.status),
          ],
        ),
        const SizedBox(height: 16),
        _DetailRow(icon: Icons.calendar_today, label: date),
        const SizedBox(height: 8),
        _DetailRow(icon: Icons.access_time, label: time),
        const SizedBox(height: 8),
        _DetailRow(icon: Icons.person, label: guestLabel),
        if (isActive) ...[
          const SizedBox(height: 24),
          if (errorText case final error?) ...[
            _SheetErrorText(error),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              if (!isPast) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: isLoading ? null : onEdit,
                    child: Text(l10n.reservationDetailEditButton),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  onPressed: isLoading ? null : onCancel,
                  child: Text(l10n.reservationDetailCancelButton),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Edit mode — pre-filled form for updating scheduledAt and people.
class _EditForm extends StatelessWidget {
  const _EditForm({
    required this.formKey,
    required this.reservation,
    required this.isLoading,
    required this.errorText,
    required this.onSave,
    required this.onDiscard,
  });

  final GlobalKey<FormBuilderState> formKey;
  final ReservationModel reservation;
  final bool isLoading;
  final String? errorText;
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  DateTime? _readDate() =>
      formKey.currentState?.fields['date']?.value as DateTime?;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return FormBuilder(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.reservationEditTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 24),
          FormBuilderDateTimePicker(
            name: 'date',
            inputType: InputType.date,
            initialValue: reservation.scheduledAt.toLocal(),
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 62)),
            decoration: InputDecoration(
              labelText: l10n.reservationEditDateLabel,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.calendar_today),
            ),
            validator: (value) =>
                value == null ? l10n.reservationEditSelectDate : null,
          ),
          const SizedBox(height: 16),
          FormBuilderDateTimePicker(
            name: 'time',
            inputType: InputType.time,
            // initialValue seeds both date and time pickers from scheduledAt;
            // each picker uses only its relevant part (date or hour/minute).
            initialValue: reservation.scheduledAt.toLocal(),
            decoration: InputDecoration(
              labelText: l10n.reservationEditTimeLabel,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.access_time),
            ),
            validator: (time) {
              final date = _readDate();
              // Keeping the original slot is always allowed, even when it is
              // now under the lead time — the save won't send scheduledAt.
              if (date != null &&
                  time != null &&
                  _isOriginalTime(
                    _combineDateAndTime(date, time),
                    reservation.scheduledAt,
                  )) {
                return null;
              }
              return reservationTimeValidator(
                readDate: _readDate,
                requiredMessage: l10n.reservationEditSelectTime,
                tooSoonMessage: l10n.validatorReservationTooSoon(
                  ReservationRules.minLeadMinutes,
                ),
              )(time);
            },
          ),
          const SizedBox(height: 16),
          AppTextField(
            name: 'people',
            label: l10n.reservationEditGuestsLabel,
            initialValue: reservation.people.toString(),
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            validator: personsValidator(
              requiredMessage: l10n.validatorGuestsRequired,
              invalidNumberMessage: l10n.validatorGuestsInvalidNumber,
              tooFewMessage: l10n.validatorGuestsTooFew,
              tooManyMessage: l10n.validatorGuestsTooMany,
            ),
          ),
          const SizedBox(height: 24),
          if (errorText case final error?) ...[
            _SheetErrorText(error),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isLoading ? null : onDiscard,
                  child: Text(l10n.reservationEditDiscardButton),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: isLoading ? null : onSave,
                  child: isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.reservationEditSaveButton),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Joins the date picker's day with the time picker's hour and minute.
DateTime _combineDateAndTime(DateTime date, DateTime time) =>
    DateTime(date.year, date.month, date.day, time.hour, time.minute);

/// Whether the local, minute-precision [scheduledAt] picked in the form is the
/// reservation's [original] slot (a UTC instant from the API).
bool _isOriginalTime(DateTime scheduledAt, DateTime original) {
  final local = original.toLocal();
  final originalToMinute = DateTime(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  );
  return scheduledAt == originalToMinute;
}

/// Error-coloured message shown above the sheet's action buttons.
class _SheetErrorText extends StatelessWidget {
  const _SheetErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
  }
}

/// A labelled row with a leading icon — used in the detail view.
class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}
