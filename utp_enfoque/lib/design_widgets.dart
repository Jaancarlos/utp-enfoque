import 'package:flutter/material.dart';
import 'app_theme.dart';

const success = Color(0xFF087F5B);
const successTint = Color(0xFFECFDF5);
const dangerTint = Color(0xFFFFF5F3);

class DesignHeader extends StatelessWidget {
  const DesignHeader(this.title, {this.onBack, this.trailing, super.key});
  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (onBack != null) ...[
        SizedBox(
          width: 44,
          height: 44,
          child: OutlinedButton(
            onPressed: onBack,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
            ),
            child: Semantics(
              label: 'Volver',
              child: const DesignIcon('fig_1efe9', size: 21),
            ),
          ),
        ),
        const SizedBox(width: 12),
      ],
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            height: 1.33,
          ),
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ],
  );
}

/// The footer stays near the bottom on tall screens and scrolls naturally with
/// the content when text enlargement or the keyboard needs more space.
class DesignPage extends StatelessWidget {
  const DesignPage({
    required this.title,
    required this.children,
    this.actions = const [],
    this.onBack,
    this.trailing,
    this.canPop = true,
    super.key,
  });
  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool canPop;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: canPop,
    child: Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (bounds.maxHeight - 20).clamp(0, double.infinity),
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DesignHeader(title, onBack: onBack, trailing: trailing),
                    const SizedBox(height: 28),
                    ...children,
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const Spacer(),
                      ...actions.expand((a) => [a, const SizedBox(height: 10)]),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class InfoTile extends StatelessWidget {
  const InfoTile({
    required this.asset,
    required this.title,
    required this.body,
    this.color,
    this.accent,
    this.titleColor,
    this.padding = 14,
    super.key,
  });
  final String asset, title, body;
  final Color? color, accent;
  final Color? titleColor;
  final double padding;
  @override
  Widget build(BuildContext context) => SurfaceCard(
    color: color,
    borderColor: accent,
    padding: padding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color == null ? background : Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: DesignIcon(
            asset,
            size: 18,
            color: Theme.of(context).colorScheme.primary == ink ? ink : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: titleColor ?? accent ?? ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                body,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class ProfileOption extends StatelessWidget {
  const ProfileOption({
    required this.asset,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
    super.key,
  });
  final String asset, title, subtitle;
  final VoidCallback? onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: danger ? Colors.white : background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: DesignIcon(asset, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: danger ? brand : ink,
                    height: 1.43,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DesignIcon(danger ? 'fig_c1c98' : 'fig_afca2', size: 14),
        ],
      ),
    ),
  );
}

Widget sectionLabel(String label) => Padding(
  padding: const EdgeInsets.only(top: 12, bottom: 4),
  child: Text(
    label,
    style: const TextStyle(
      fontSize: 12,
      color: secondary,
      fontWeight: FontWeight.w600,
    ),
  ),
);
Widget titleBlock(BuildContext context, String title, String body) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(title, style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: 8),
    Text(
      body,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  ],
);
