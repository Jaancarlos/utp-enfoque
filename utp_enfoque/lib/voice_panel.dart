import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'app_theme.dart';

class VoicePanel extends StatefulWidget {
  const VoicePanel({super.key});
  @override
  State<VoicePanel> createState() => _VoicePanelState();
}

class _VoicePanelState extends State<VoicePanel> with WidgetsBindingObserver {
  // The plugin initializes once per app, so its callbacks outlive each sheet.
  static final _events = ValueNotifier<int>(0);
  static String? _lastError;
  final _speech = SpeechToText();
  String _words = '';
  String? _error;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _events.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) {
      setState(() {
        _error = _lastError;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _speech.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _events.removeListener(_refresh);
    _speech.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _lastError = null;
    setState(() {
      _starting = true;
      _error = null;
      _words = '';
    });
    try {
      final available = await _speech.initialize(
        options: [SpeechToText.androidNoBluetooth],
        onStatus: (_) {
          _events.value++;
        },
        onError: (error) {
          _lastError = error.errorMsg.contains('permission')
              ? 'Activa el permiso de micrófono en los ajustes del teléfono.'
              : 'No pudimos reconocer la voz. Revisa tu conexión e intenta de nuevo.';
          _events.value++;
        },
      );
      if (!mounted) return;
      if (!available) {
        setState(() {
          _error =
              'El reconocimiento de voz no está disponible. Revisa los permisos y el servicio de voz de tu teléfono.';
        });
        return;
      }
      final locales = await _speech.locales();
      if (!mounted) return;
      final spanish = locales
          .where((l) => l.localeId.startsWith('es'))
          .toList();
      if (spanish.isEmpty) {
        setState(() {
          _error =
              'Instala o habilita el idioma español en el servicio de voz del teléfono.';
        });
        return;
      }
      final peru = spanish.where(
        (l) => l.localeId.replaceAll('-', '_') == 'es_PE',
      );
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: peru.isEmpty ? spanish.first.localeId : peru.first.localeId,
          listenFor: const Duration(seconds: 40),
          pauseFor: const Duration(seconds: 4),
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
        onResult: (result) {
          if (mounted) {
            setState(() {
              _words = result.recognizedWords;
            });
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No pudimos abrir el micrófono. Puedes volver a intentarlo.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _starting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      24,
      24,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Dictar actividad',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Di el nombre, el curso, la entrega y cuándo quieres el recordatorio.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Por ejemplo, «Crear tarea Avance final del curso IHM para el viernes a las 23:59, prioridad alta y recuérdame una hora antes».',
            style: TextStyle(color: secondary),
          ),
          const SizedBox(height: 8),
          const Text(
            'Puedes pedir media hora, una hora, dos horas o un día antes. También puedes decir «sin recordatorio».',
            style: TextStyle(fontSize: 12, color: secondary),
          ),
          const SizedBox(height: 20),
          Semantics(
            liveRegion: true,
            child: SurfaceCard(
              color: tint,
              child: Text(
                _words.isEmpty
                    ? (_speech.isListening
                          ? 'Escuchando…'
                          : 'Pulsa el micrófono para empezar.')
                    : _words,
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _starting
                ? null
                : () async {
                    if (_speech.isListening) {
                      await _speech.stop();
                      if (mounted) setState(() {});
                    } else {
                      await _start();
                    }
                  },
            icon: Icon(_speech.isListening ? Icons.stop : Icons.mic_none),
            label: Text(
              _starting
                  ? 'Preparando micrófono…'
                  : _speech.isListening
                  ? 'Terminar dictado'
                  : 'Empezar dictado',
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _words.trim().isEmpty || _speech.isListening || _starting
                ? null
                : () => Navigator.pop(context, _words.trim()),
            child: const Text('Revisar datos'),
          ),
        ],
      ),
    ),
  );
}
