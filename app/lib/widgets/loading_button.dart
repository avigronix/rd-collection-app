import '../core/ui.dart';

/// Bada button: kaam chalte waqt spinner, dobara tap nahi hota. onPressed null = band (grey).
class LoadingButton extends StatelessWidget {
  const LoadingButton({super.key, required this.label, required this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator.adaptive(strokeWidth: 2.5))
            : Text(label),
      );
}
