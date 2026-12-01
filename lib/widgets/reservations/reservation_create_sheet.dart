import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';

import 'package:antigravity_client/constants/breakpoints.dart';
import 'package:antigravity_client/constants/reservation_rules.dart';
import 'package:antigravity_client/cubits/reservations/customer/customer_reservation_cubit.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/utils/error_resolver.dart';
import 'package:antigravity_client/utils/validators.dart';
import 'package:antigravity_client/widgets/app_text_field.dart';

/// Sheet for creating a new reservation.
///
/// Opened via [ReservationCreateSheet.show], which chooses between
/// [showModalBottomSheet] on mobile and [showDialog] on tablet/desktop.
///
/// On success the sheet closes automatically — [CustomerReservationActionSuccess]
/// triggers [Navigator.pop] in the listener, and the cubit immediately
/// re-fetches so [ReservationHistoryScreen] refreshes.
///
/// Failures are shown inline above the confirm button, not in a SnackBar —
/// a SnackBar renders on the page Scaffold beneath this modal and is hidden.
class ReservationCreateSheet extends StatefulWidget {
  const ReservationCreateSheet({super.key, required this.restaurantId});

  final String restaurantId;

  /// Opens the sheet adaptively based on screen size.
  ///
  /// [CustomerReservationCubit] is accessible via [MultiBlocProvider] at the
  /// app root, so no extra [BlocProvider.value] wrapper is needed here.
  static void show(BuildContext context, String restaurantId) {
    if (MediaQuery.sizeOf(context).width < Breakpoints.md) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true, // required for keyboard avoidance
        useSafeArea: true,
        builder: (_) => ReservationCreateSheet(restaurantId: restaurantId),
      );
    } else {
      showDialog(
        context: context,
        builder: (_) => Dialog(
          child: SizedBox(
            width: 480,
            child: ReservationCreateSheet(restaurantId: restaurantId),
          ),
        ),
      );
    }
  }

  @override
  State<ReservationCreateSheet> createState() => _ReservationCreateSheetState();
}

class _ReservationCreateSheetState extends State<ReservationCreateSheet> {
  final _formKey = GlobalKey<FormBuilderState>();

  // Local, not read from the cubit state: the cubit is app-level, so a
  // failure from an earlier attempt would otherwise show when the sheet reopens.
  String? _submitError;

  void _onSubmit() {
    setState(() => _submitError = null);
    if (!(_formKey.currentState?.saveAndValidate() ?? false)) return;
    final values = _formKey.currentState!.value;

    final date = values['date'] as DateTime;
    // InputType.time stores as DateTime — only hour/minute are meaningful.
    final time = values['time'] as DateTime;
    final scheduledAt = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    final people = int.parse(values['people'] as String);

    context.read<CustomerReservationCubit>().create(
      restaurantId: widget.restaurantId,
      scheduledAt: scheduledAt,
      people: people,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CustomerReservationCubit, CustomerReservationState>(
      listener: (context, state) {
        if (state is CustomerReservationActionSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppLocalizations.of(context)!.reservationCreateSuccess,
              ),
            ),
          );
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
        final l10n = AppLocalizations.of(context)!;
        final isLoading = state is CustomerReservationActionInProgress;
        return Padding(
          // Push content above the keyboard on mobile.
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: 24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: FormBuilder(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.reservationCreateTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 24),
                FormBuilderDateTimePicker(
                  name: 'date',
                  inputType: InputType.date,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 62)),
                  decoration: InputDecoration(
                    labelText: l10n.reservationCreateDateLabel,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.calendar_today),
                  ),
                  validator: (value) =>
                      value == null ? l10n.reservationCreateSelectDate : null,
                ),
                const SizedBox(height: 16),
                FormBuilderDateTimePicker(
                  name: 'time',
                  inputType: InputType.time,
                  decoration: InputDecoration(
                    labelText: l10n.reservationCreateTimeLabel,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.access_time),
                  ),
                  validator: reservationTimeValidator(
                    readDate: () =>
                        _formKey.currentState?.fields['date']?.value
                            as DateTime?,
                    requiredMessage: l10n.reservationCreateSelectTime,
                    tooSoonMessage: l10n.validatorReservationTooSoon(
                      ReservationRules.minLeadMinutes,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  name: 'people',
                  label: l10n.reservationCreateGuestsLabel,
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
                if (_submitError case final error?) ...[
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: isLoading ? null : _onSubmit,
                  child: isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.reservationCreateConfirmButton),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
