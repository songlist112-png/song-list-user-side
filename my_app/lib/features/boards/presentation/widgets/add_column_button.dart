import 'package:flutter/material.dart';

class AddColumnButton extends StatelessWidget {
  final VoidCallback onTap;

  const AddColumnButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add another column'),
        style: FilledButton.styleFrom(
          backgroundColor: colors.surfaceContainerHighest,
          foregroundColor: colors.onSurface,
          alignment: Alignment.centerLeft,
          minimumSize: const Size(0, kMinInteractiveDimension),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
