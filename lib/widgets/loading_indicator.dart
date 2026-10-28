import 'package:material_ui/material_ui.dart';

/// Reusable centered spinner — drop-in for any loading state.
class LoadingIndicator extends StatelessWidget {
  const LoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}
