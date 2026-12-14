import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme/appearance_controller.dart';

class AppearanceAction extends StatelessWidget {
  const AppearanceAction({super.key});

  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<AppearanceController?>();
    if (appearance == null) return const SizedBox.shrink();

    return PopupMenuButton<ThemeMode>(
      tooltip: 'Appearance',
      icon: const Icon(Icons.contrast),
      initialValue: appearance.mode,
      onSelected: (mode) async {
        if (await appearance.setMode(mode) || !context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appearance changed for this session.')),
        );
      },
      itemBuilder: (context) => [
        for (final (mode, label) in const [
          (ThemeMode.light, 'Light'),
          (ThemeMode.dark, 'Dark'),
          (ThemeMode.system, 'Use device setting'),
        ])
          CheckedPopupMenuItem(
            value: mode,
            checked: appearance.mode == mode,
            child: Text(label),
          ),
      ],
    );
  }
}
