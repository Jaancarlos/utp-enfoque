import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_theme.dart';

class Coachmark {
  static String key(String owner, String name) =>
      'utp_enfoque.coachmark.v1.$owner.$name';
  static Future<void> show({
    required BuildContext context,
    required GlobalKey target,
    required SharedPreferences preferences,
    required String owner,
    required String name,
    required String eyebrow,
    required String title,
    required String body,
    required String arrow,
    VoidCallback? onTarget,
  }) async {
    if (preferences.getBool(key(owner, name)) == true || !context.mounted) {
      return;
    }
    final targetContext = target.currentContext;
    if (targetContext == null) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation != null && animation.status != AnimationStatus.completed) {
      final ready = Completer<void>();
      void listener(AnimationStatus status) {
        if (status == AnimationStatus.completed ||
            status == AnimationStatus.dismissed) {
          ready.complete();
        }
      }

      animation.addStatusListener(listener);
      await ready.future;
      animation.removeStatusListener(listener);
    }
    // Anchors offer the guide only when visible. Preserve their scroll position.
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted ||
        !targetContext.mounted ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final render = targetContext.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return;
    final rect = render.localToGlobal(Offset.zero) & render.size;
    final tapped = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Guía de $name',
      barrierColor: Colors.transparent,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      pageBuilder: (context, _, _) => _CoachmarkOverlay(
        rect: rect,
        eyebrow: eyebrow,
        title: title,
        body: body,
        arrow: arrow,
        onTarget: onTarget == null ? null : () => Navigator.pop(context, true),
      ),
    );
    await preferences.setBool(key(owner, name), true);
    if (tapped == true && context.mounted) onTarget?.call();
  }

  static Future<void> reset(SharedPreferences preferences, String owner) async {
    for (final name in ['agregar', 'recordatorio', 'completar']) {
      await preferences.remove(key(owner, name));
    }
  }
}

class _CoachmarkOverlay extends StatelessWidget {
  const _CoachmarkOverlay({
    required this.rect,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.arrow,
    this.onTarget,
  });
  final Rect rect;
  final String eyebrow, title, body, arrow;
  final VoidCallback? onTarget;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context),
        safe = MediaQuery.paddingOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final roomAbove = rect.top - safe.top - 24;
    final below = roomAbove < 250 || scale > 1.4;
    final messageTop = below
        ? (safe.top + 64)
        : (rect.top - 320).clamp(safe.top + 70, size.height - 310);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _Spotlight(rect.inflate(rect.width < 80 ? 10 : 6)),
            ),
          ),
          Positioned(
            top: safe.top + 2,
            right: 24,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: ink,
              ),
              tooltip: 'Cerrar guía',
              onPressed: () => Navigator.pop(context, false),
              icon: const DesignIcon('fig_d5dae', size: 20),
            ),
          ),
          if (!below)
            Positioned(
              right: (size.width - rect.right + 18).clamp(16, size.width - 110),
              top:
                  rect.top -
                  (arrow == 'fig_dc48d'
                      ? 105
                      : arrow == 'fig_00956'
                      ? 80
                      : 113),
              child: SvgPicture.asset(
                'assets/icons/$arrow.svg',
                width: arrow == 'fig_dc48d'
                    ? 88
                    : arrow == 'fig_00956'
                    ? 99
                    : 102,
                height: arrow == 'fig_dc48d'
                    ? 105
                    : arrow == 'fig_00956'
                    ? 80
                    : 113,
                excludeFromSemantics: true,
              ),
            ),
          Positioned(
            left: rect.left,
            top: rect.top,
            width: rect.width,
            height: rect.height,
            child: Semantics(
              label: title,
              button: true,
              child: GestureDetector(
                onTap: onTarget ?? () => Navigator.pop(context, false),
                behavior: HitTestBehavior.opaque,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            top: messageTop,
            bottom: below ? 24 : null,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    eyebrow,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(166, 52),
                    ),
                    child: const Text('Entendido'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CoachmarkAnchor extends StatefulWidget {
  const CoachmarkAnchor({
    required this.child,
    required this.preferences,
    required this.owner,
    required this.name,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.arrow,
    this.enabled = true,
    this.onTarget,
    super.key,
  });
  final Widget child;
  final SharedPreferences preferences;
  final String owner, name, eyebrow, title, body, arrow;
  final bool enabled;
  final VoidCallback? onTarget;
  @override
  State<CoachmarkAnchor> createState() => _CoachmarkAnchorState();
}

class _CoachmarkAnchorState extends State<CoachmarkAnchor> {
  final _target = GlobalKey();
  ScrollPosition? _scroll;
  bool _offered = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.removeListener(_checkVisible);
    _scroll?.isScrollingNotifier.removeListener(_checkVisible);
    _scroll = Scrollable.maybeOf(context)?.position;
    _scroll?.addListener(_checkVisible);
    _scroll?.isScrollingNotifier.addListener(_checkVisible);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisible());
  }

  void _checkVisible() {
    if (!mounted ||
        _offered ||
        !widget.enabled ||
        _scroll?.isScrollingNotifier.value == true ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final box = _target.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final area = box.localToGlobal(Offset.zero) & box.size;
    final media = MediaQuery.of(context);
    if (area.top < media.padding.top + 44 ||
        area.bottom >
            media.size.height -
                media.viewInsets.bottom -
                media.padding.bottom -
                8) {
      return;
    }
    _offered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await Coachmark.show(
        context: context,
        target: _target,
        preferences: widget.preferences,
        owner: widget.owner,
        name: widget.name,
        eyebrow: widget.eyebrow,
        title: widget.title,
        body: widget.body,
        arrow: widget.arrow,
        onTarget: widget.onTarget,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_checkVisible);
    _scroll?.isScrollingNotifier.removeListener(_checkVisible);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SizedBox(key: _target, child: widget.child);
}

class _Spotlight extends CustomPainter {
  _Spotlight(this.rect);
  final Rect rect;
  @override
  void paint(Canvas canvas, Size size) {
    final cut = RRect.fromRectAndRadius(rect, const Radius.circular(20));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(cut);
    canvas.drawPath(path, Paint()..color = ink.withValues(alpha: .88));
    canvas.drawRRect(
      cut,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _Spotlight old) => rect != old.rect;
}
