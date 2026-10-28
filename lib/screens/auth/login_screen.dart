import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:go_router/go_router.dart';

import 'package:antigravity_client/cubits/auth/auth_bloc.dart';
import 'package:antigravity_client/l10n/app_localizations.dart';
import 'package:antigravity_client/utils/error_resolver.dart';
import 'package:antigravity_client/utils/validators.dart';
import 'package:antigravity_client/widgets/app_text_field.dart';
import 'package:antigravity_client/widgets/loading_indicator.dart';

/// Login screen — email + password form backed by [AuthBloc].
///
/// Navigation on success is handled by [GoRouterRefreshStream] in the router —
/// any [AuthAuthenticated] emission automatically re-evaluates the auth guard
/// and redirects to the user's home. No manual navigation needed here.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormBuilderState>();

  void _onSubmit() {
    if (!(_formKey.currentState?.saveAndValidate() ?? false)) return;
    final values = _formKey.currentState!.value;
    context.read<AuthBloc>().add(
      AuthLoginRequested(
        email: (values['email'] as String).trim(),
        password: values['password'] as String,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocConsumer<AuthBloc, AuthState>(
        listener: (context, state) {
          if (state is AuthFailure) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  resolveErrorMessage(
                    context,
                    message: state.message,
                    code: state.code,
                  ),
                ),
              ),
            );
          }
          // AuthAuthenticated triggers GoRouterRefreshStream — the router
          // redirect fires automatically, no manual navigation needed.
        },
        builder: (context, state) {
          if (state is AuthLoading) return const LoadingIndicator();
          return _buildForm();
        },
      ),
    );
  }

  Widget _buildForm() {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: FormBuilder(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.loginTitle,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.loginSubtitle,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 32),
                  AppTextField(
                    name: 'email',
                    label: l10n.loginEmailLabel,
                    hint: l10n.loginEmailHint,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    validator: emailValidator(
                      requiredMessage: l10n.validatorEmailRequired,
                      invalidMessage: l10n.validatorEmailInvalid,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    name: 'password',
                    label: l10n.loginPasswordLabel,
                    obscureText: true,
                    textInputAction: TextInputAction.done,
                    validator: passwordValidator(
                      requiredMessage: l10n.validatorPasswordRequired,
                      tooShortMessage: l10n.validatorPasswordTooShort,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _onSubmit,
                    child: Text(l10n.loginSubmitButton),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(l10n.loginNoAccount),
                      TextButton(
                        onPressed: () => context.go('/signup'),
                        child: Text(l10n.loginSignUpLink),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
