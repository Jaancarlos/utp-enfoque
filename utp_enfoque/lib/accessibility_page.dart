import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'app_theme.dart';
import 'design_widgets.dart';

class AccessibilityPage extends StatefulWidget {
  const AccessibilityPage({required this.settings, super.key});
  final AppSettings settings;
  @override
  State<AccessibilityPage> createState() => _AccessibilityPageState();
}

class _AccessibilityPageState extends State<AccessibilityPage> {
  bool _busy = false;
  String? _error;
  Future<void> _update(String key, bool value) async {
    setState(() => _busy = true);
    try {
      await widget.settings.update(key, value);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No se pudo guardar el ajuste. Vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    setState(() => _busy = true);
    try {
      await widget.settings.reset();
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No pudimos restablecer los ajustes. Inténtalo nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _option(
    String key,
    String title,
    String description,
    String standardIcon,
    String highIcon,
    bool value,
  ) {
    final high = widget.settings.highContrast;
    final active = high ? ink : brand;
    final switchAsset = high
        ? (value ? 'fig_f5ce3' : 'fig_35826')
        : (value ? 'fig_52d0d' : 'fig_0a1bd');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        label: '$title. $description',
        toggled: value,
        enabled: !_busy,
        button: true,
        onTap: _busy ? null : () => _update(key, !value),
        child: ExcludeSemantics(
          child: Material(
            color: high
                ? Colors.white
                : value
                ? tint
                : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: high
                    ? ink
                    : value
                    ? brand
                    : border,
                width: high ? 2 : 1,
              ),
            ),
            child: InkWell(
              onTap: _busy ? null : () => _update(key, !value),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: high ? Colors.white : tint,
                        border: high ? Border.all(color: ink, width: 2) : null,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: DesignIcon(
                        high ? highIcon : standardIcon,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            description,
                            style: TextStyle(
                              fontSize: 12,
                              color: high ? ink : secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 78,
                      child: Column(
                        children: [
                          SvgPicture.asset(
                            'assets/icons/$switchAsset.svg',
                            width: 56,
                            height: 32,
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            value ? 'Activado' : 'Desactivado',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: high
                                  ? ink
                                  : value
                                  ? active
                                  : secondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) => MediaQuery(
      // Keep controls stable as in Figma; respect the system text preference.
      data: MediaQuery.of(context).copyWith(
        textScaler: MediaQueryData.fromView(View.of(context)).textScaler,
      ),
      child: DesignPage(
        title: 'Accesibilidad',
        onBack: () => Navigator.pop(context),
        trailing: const SizedBox(
          width: 96,
          child: FittedBox(child: BrandLogo()),
        ),
        actions: [
          FilledButton(
            onPressed: _busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          AccessibilityPreview(settings: widget.settings),
                    ),
                  ),
            child: const Text('Ver vista previa'),
          ),
          OutlinedButton(
            onPressed:
                _busy ||
                    !(widget.settings.largeText ||
                        widget.settings.highContrast ||
                        widget.settings.reduceMotion)
                ? null
                : _reset,
            child: const Text('Restablecer ajustes'),
          ),
        ],
        children: [
          Text(
            'PREFERENCIAS DE LECTURA',
            style: TextStyle(
              fontSize: 12,
              color: widget.settings.highContrast ? ink : brand,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          titleBlock(
            context,
            'Adapta tu experiencia',
            'Elige los ajustes que hagan más cómoda tu navegación.',
          ),
          const SizedBox(height: 16),
          _option(
            'largeText',
            'Texto más grande',
            'Amplía el texto hasta el 200 %.',
            'fig_fdb35',
            'fig_9d09c',
            widget.settings.largeText,
          ),
          _option(
            'highContrast',
            'Alto contraste',
            'Refuerza texto, contornos y estados.',
            'fig_f386b',
            'fig_980c7',
            widget.settings.highContrast,
          ),
          _option(
            'reduceMotion',
            'Reducir movimiento',
            'Abre la vista previa sin animación.',
            'fig_41009',
            'fig_322c7',
            widget.settings.reduceMotion,
          ),
          InfoTile(
            asset: widget.settings.highContrast ? 'fig_1b074' : 'fig_1b941',
            title: 'Comprueba el cambio',
            titleColor: widget.settings.highContrast ? ink : brand,
            body:
                'Abre la vista previa para comparar la lectura y la transición.',
            color: widget.settings.highContrast ? Colors.white : tint,
            accent: widget.settings.highContrast ? ink : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class AccessibilityPreview extends StatelessWidget {
  const AccessibilityPreview({required this.settings, super.key});
  final AppSettings settings;
  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= 2;
    final cards = [
      InfoTile(asset: 'fig_95667', title: 'Entrega', body: '15 oct · 23:59'),
      InfoTile(asset: 'fig_8d454', title: 'Prioridad', body: 'Alta'),
    ];
    return DesignPage(
      title: 'Vista previa',
      onBack: () => Navigator.pop(context),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: settings.highContrast ? Colors.white : tint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          large ? '200 %' : '100 %',
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 12,
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Volver a ajustes'),
        ),
      ],
      children: [
        Text(
          'DETALLE DE ACTIVIDAD',
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Avance de Proyecto Final',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Diseño y Arquitectura de Software',
          style: TextStyle(color: secondary),
        ),
        const SizedBox(height: 16),
        if (large) ...[
          cards[0],
          const SizedBox(height: 12),
          cards[1],
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 10),
              Expanded(child: cards[1]),
            ],
          ),
        const SizedBox(height: 16),
        const SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Descripción',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 8),
              Text(
                'Prepara el avance para la evaluación del curso.',
                style: TextStyle(color: secondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
