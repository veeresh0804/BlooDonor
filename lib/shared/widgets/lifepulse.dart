import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme/app_theme.dart';

/// A scrollable reading surface. Lists inside it should shrink-wrap.
class LifePulsePage extends StatelessWidget {
  const LifePulsePage({
    super.key,
    required this.child,
    this.maxWidth = 1100,
    this.padding = const EdgeInsets.all(AppSpacing.s24),
  });
  final Widget child;
  final double maxWidth;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

class LpHeader extends StatelessWidget {
  const LpHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
  });
  final String eyebrow, title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow.toUpperCase(),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    letterSpacing: 1.7,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.headlineLarge),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 16), trailing!],
        ],
      ),
    );
  }
}

class LpCard extends StatelessWidget {
  const LpCard({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(AppSpacing.s24),
  });
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Card(
    color: color,
    child: Padding(padding: padding, child: child),
  );
}

class LpSection extends StatelessWidget {
  const LpSection({super.key, required this.title, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 16),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (subtitle != null)
                Text(subtitle!, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
        ?action,
      ],
    ),
  );
}

class LpStatus extends StatelessWidget {
  const LpStatus({super.key, required this.label, this.color, this.icon});
  final String label;
  final Color? color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppStatusColors.foreground(scheme, color ?? scheme.primary);
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LpChoiceSurface extends StatefulWidget {
  const LpChoiceSurface({
    super.key,
    required this.selected,
    required this.accent,
    required this.child,
    required this.onTap,
    this.padding = const EdgeInsets.all(14),
  });

  final bool selected;
  final Color accent;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  State<LpChoiceSurface> createState() => _LpChoiceSurfaceState();
}

class _LpChoiceSurfaceState extends State<LpChoiceSurface> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = AppStatusColors.foreground(scheme, widget.accent);
    final focused = _focused && widget.onTap != null;
    return Semantics(
      selected: widget.selected,
      button: widget.onTap != null,
      child: Material(
        color: widget.selected
            ? Color.alphaBlend(
                foreground.withValues(alpha: .14),
                scheme.surface,
              )
            : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            width: focused ? 2 : 1,
            color: focused
                ? scheme.primary
                : widget.selected
                ? foreground
                : scheme.outline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (focused) => setState(() => _focused = focused),
          focusColor: scheme.primary.withValues(alpha: .12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class LpEmptyState extends StatelessWidget {
  const LpEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
  });
  final IconData icon;
  final String title, message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => LpCard(
    child: Column(
      children: [
        Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: AppSpacing.s16),
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(message, textAlign: TextAlign.center),
        if (onRetry != null) ...[
          const SizedBox(height: AppSpacing.s16),
          LpButton(label: 'Try again', onPressed: onRetry, icon: Icons.refresh),
        ],
      ],
    ),
  );
}

class LpSkeleton extends StatelessWidget {
  const LpSkeleton({super.key, this.height = 110});
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading content',
    child: ExcludeSemantics(
      child: Container(
        height: height,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(AppSpacing.s20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FractionallySizedBox(
              widthFactor: .45,
              child: Container(
                height: 14,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            const SizedBox(height: 14),
            FractionallySizedBox(
              widthFactor: .8,
              child: Container(
                height: 10,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class LpEntrance extends StatefulWidget {
  const LpEntrance({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;
  @override
  State<LpEntrance> createState() => _LpEntranceState();
}

class _LpEntranceState extends State<LpEntrance> {
  bool visible = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Content remains fully visible to semantics and never blocks interaction.
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSlide(
      offset: visible || reduced ? Offset.zero : const Offset(0, .025),
      duration: reduced
          ? Duration.zero
          : Duration(milliseconds: 220 + widget.order.clamp(0, 4) * 35),
      curve: Curves.easeOutCubic,
      child: widget.child,
    );
  }
}

class LpMetric extends StatelessWidget {
  const LpMetric({
    super.key,
    required this.value,
    required this.label,
    this.icon,
  });
  final String value, label;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => LpCard(
    padding: const EdgeInsets.all(AppSpacing.s20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: AppSpacing.s16),
        ],
        if (int.tryParse(value) case final int number)
          LpAnimatedCounter(value: number)
        else
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.s4),
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );
}

class LpAnimatedCounter extends StatelessWidget {
  const LpAnimatedCounter({super.key, required this.value});
  final int value;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value',
    excludeSemantics: true,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: value.toDouble(), end: value.toDouble()),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, number, child) => Text(
        '${number.round()}',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
    ),
  );
}

class LpButton extends StatelessWidget {
  const LpButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.secondary = false,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool secondary, loading;
  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading) ...[
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
        ] else if (icon != null) ...[
          Icon(icon, size: 20),
          const SizedBox(width: 10),
        ],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    void activate() {
      HapticFeedback.selectionClick();
      onPressed?.call();
    }

    return secondary
        ? OutlinedButton(
            onPressed: loading || onPressed == null ? null : activate,
            child: child,
          )
        : FilledButton(
            onPressed: loading || onPressed == null ? null : activate,
            child: child,
          );
  }
}

class LpJourney extends StatelessWidget {
  const LpJourney({
    super.key,
    required this.labels,
    required this.currentIndex,
  });
  final List<String> labels;
  final int currentIndex;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < labels.length; i++)
        Semantics(
          label:
              'Step ${i + 1} of ${labels.length}: ${labels[i]}${i == currentIndex ? ', current' : ''}',
          child: ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= currentIndex
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                      ),
                      child: Icon(
                        i < currentIndex ? Icons.check : Icons.circle,
                        size: i < currentIndex ? 18 : 8,
                        color: i <= currentIndex
                            ? Theme.of(context).colorScheme.onPrimary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (i < labels.length - 1)
                      AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 350),
                        width: 2,
                        height: 28,
                        color: i < currentIndex
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outlineVariant,
                      ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5, bottom: 24),
                    child: Text(
                      labels[i],
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
