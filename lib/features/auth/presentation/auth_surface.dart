import 'package:flutter/material.dart';
import '../../../shared/widgets/appearance_action.dart';
import '../../../shared/widgets/lifepulse.dart';

/// One reading surface for phone login, verification and onboarding.
class AuthSurface extends StatelessWidget {
  const AuthSurface({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.child,
    this.back = false,
  });
  final String eyebrow, title, description;
  final Widget child;
  final bool back;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final introduction = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.bloodtype_rounded,
                color: theme.colorScheme.onPrimary,
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text('BlooDonor', style: theme.textTheme.titleLarge),
            ),
            const AppearanceAction(),
          ],
        ),
        const SizedBox(height: 40),
        LpHeader(eyebrow: eyebrow, title: title, subtitle: description),
        const SizedBox(height: 8),
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            LpStatus(label: 'Donors & hospitals', icon: Icons.favorite_outline),
            LpStatus(
              label: 'Phone verification',
              icon: Icons.phonelink_lock_outlined,
            ),
          ],
        ),
        if (MediaQuery.sizeOf(context).width >= 868) ...[
          const SizedBox(height: 32),
          Text(
            'A little of you.\nA lifeline for someone.',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Connect with your community. Respond with care. Make every donation journey count.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ],
    );
    return Scaffold(
      appBar: back ? AppBar(title: const Text('BlooDonor')) : null,
      body: SafeArea(
        child: LifePulsePage(
          maxWidth: 1120,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final form = LpEntrance(order: 1, child: LpCard(child: child));
              if (constraints.maxWidth >= 820) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: LpEntrance(child: introduction)),
                      const SizedBox(width: 64),
                      Expanded(child: form),
                    ],
                  ),
                );
              }
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      introduction,
                      const SizedBox(height: 24),
                      form,
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class AuthError extends StatelessWidget {
  const AuthError(this.message, {super.key});
  final String? message;
  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              message!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
        );
}

class AuthRoleCard extends StatelessWidget {
  const AuthRoleCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title, description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? colors.primary : colors.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: colors.primary),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? colors.primary : colors.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
